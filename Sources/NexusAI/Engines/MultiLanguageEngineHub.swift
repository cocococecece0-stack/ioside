import Foundation
import JavaScriptCore

enum EngineKind: String, CaseIterable, Identifiable {
    case jsCore = "JavaScriptCore"
    case webKitHTML = "WKWebView HTML/DOM"
    case swiftAnalyzer = "Swift Code Engine"
    case pythonEngine = "Python Script Engine"
    case luaEngine = "Lua Script Engine"
    case cFamilyEngine = "C/C++/C# Engine"
    case jvmEngine = "Java/Kotlin Engine"
    case systemsEngine = "Rust/Go Engine"
    case webBackendEngine = "PHP/Ruby Engine"
    case dataQueryEngine = "SQL/JSON/Data Engine"
    case markupDocsEngine = "Markdown/HTML/Config Engine"

    var id: String { rawValue }

    /// Engines that can really execute code on-device inside iOS sandbox.
    /// Others are analysed locally and executed via the remote runner.
    var runsDirectlyOnDevice: Bool {
        switch self {
        case .jsCore, .webKitHTML, .dataQueryEngine, .markupDocsEngine:
            return true
        default:
            return false
        }
    }
}

struct LanguageDescriptor: Identifiable, Hashable {
    let id: String
    let name: String
    let extensions: [String]
    let engine: EngineKind
    let keywords: [String]
    let lineComment: String
    let starterTemplate: String
}

struct CodeDiagnostic: Identifiable, Hashable {
    enum Severity: String {
        case info = "INFO"
        case warning = "WARN"
        case error = "ERR"
    }

    let id = UUID()
    let line: Int
    let severity: Severity
    let message: String
}

struct EngineRunResult {
    let languageName: String
    let engineName: String
    let output: String
    let diagnostics: [CodeDiagnostic]
    let executedLocally: Bool
}

/// Maps the app's LanguageRegistry (29 languages) onto execution engines
/// and provides light local analysis plus real on-device execution where
/// iOS allows it (JS via JavaScriptCore, JSON validation, SQL/HTML stats).
enum MultiLanguageEngineHub {
    static let languages: [LanguageDescriptor] = LanguageRegistry.all.map { spec in
        LanguageDescriptor(
            id: spec.id,
            name: spec.name,
            extensions: spec.extensions + spec.fileNames.map { ($0 as NSString).pathExtension.lowercased() }.filter { !$0.isEmpty },
            engine: engineKind(forLanguageID: spec.id),
            keywords: spec.keywords,
            lineComment: spec.lineComment,
            starterTemplate: spec.starterSnippet
        )
    }

    static func engineKind(forLanguageID id: String) -> EngineKind {
        switch id {
        case "swift": return .swiftAnalyzer
        case "javascript", "typescript", "jsx", "tsx": return .jsCore
        case "html", "css", "scss": return .webKitHTML
        case "python": return .pythonEngine
        case "lua": return .luaEngine
        case "c", "cpp", "csharp": return .cFamilyEngine
        case "java", "kotlin": return .jvmEngine
        case "rust", "go": return .systemsEngine
        case "php", "ruby": return .webBackendEngine
        case "sql", "json": return .dataQueryEngine
        default: return .markupDocsEngine
        }
    }

    static func language(forFileURL url: URL) -> LanguageDescriptor {
        if let spec = LanguageRegistry.detect(forFileURL: url),
           let descriptor = languages.first(where: { $0.id == spec.id }) {
            return descriptor
        }
        return languages.first ?? LanguageDescriptor(
            id: "text", name: "Текст", extensions: [], engine: .markupDocsEngine,
            keywords: [], lineComment: "", starterTemplate: "")
    }

    static func language(id: String) -> LanguageDescriptor? {
        languages.first { $0.id == id }
    }

    static func analyze(code: String, language: LanguageDescriptor) -> [CodeDiagnostic] {
        var diags: [CodeDiagnostic] = []
        let lines = code.components(separatedBy: "\n")
        var parenDepth = 0
        var braceDepth = 0
        var bracketDepth = 0

        for (idx, line) in lines.enumerated() {
            let lineNo = idx + 1
            if line.contains("TODO") || line.contains("FIXME") {
                diags.append(CodeDiagnostic(line: lineNo, severity: .info,
                                            message: "Найдена пометка TODO/FIXME"))
            }
            for ch in line {
                switch ch {
                case "(": parenDepth += 1
                case ")": parenDepth -= 1
                case "{": braceDepth += 1
                case "}": braceDepth -= 1
                case "[": bracketDepth += 1
                case "]": bracketDepth -= 1
                default: break
                }
            }
        }
        if parenDepth != 0 {
            diags.append(CodeDiagnostic(line: lines.count, severity: .error,
                                        message: "Несбалансированные круглые скобки ()"))
        }
        if braceDepth != 0 {
            diags.append(CodeDiagnostic(line: lines.count, severity: .error,
                                        message: "Несбалансированные фигурные скобки {}"))
        }
        if bracketDepth != 0 {
            diags.append(CodeDiagnostic(line: lines.count, severity: .error,
                                        message: "Несбалансированные квадратные скобки []"))
        }
        return diags
    }

    static func executeLocally(code: String, language: LanguageDescriptor) -> EngineRunResult {
        let diags = analyze(code: code, language: language)

        switch language.engine {
        case .jsCore:
            return executeJavaScript(code: code, language: language, diagnostics: diags)
        case .dataQueryEngine where language.id == "json":
            if let data = code.data(using: .utf8),
               let obj = try? JSONSerialization.jsonObject(with: data),
               let pretty = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]),
               let str = String(data: pretty, encoding: .utf8) {
                return EngineRunResult(languageName: language.name, engineName: language.engine.rawValue,
                                       output: "JSON валиден.\n\n\(str)", diagnostics: diags, executedLocally: true)
            }
            return EngineRunResult(languageName: language.name, engineName: language.engine.rawValue,
                                   output: "Некорректный JSON", diagnostics: diags, executedLocally: true)
        default:
            let native = NativeCoreBridge.analyze(code)
            let summary = """
            Движок: \(language.engine.rawValue) (\(language.name))
            Статус: локальный анализ выполнен (\(native.lineCount) строк, \(native.wordCount) слов, диагностик: \(diags.count)).
            Прямой запуск на устройстве доступен для JS/TS (JavaScriptCore), HTML/CSS (WKWebView) и JSON; остальные рантаймы — через CLI `remote <команда>` на подключённом сервере.
            """
            return EngineRunResult(languageName: language.name, engineName: language.engine.rawValue,
                                   output: summary, diagnostics: diags,
                                   executedLocally: language.engine.runsDirectlyOnDevice)
        }
    }

    private static func executeJavaScript(code: String, language: LanguageDescriptor,
                                          diagnostics: [CodeDiagnostic]) -> EngineRunResult {
        guard let ctx = JSContext() else {
            return EngineRunResult(languageName: language.name, engineName: language.engine.rawValue,
                                   output: "Ошибка создания JSContext", diagnostics: diagnostics, executedLocally: true)
        }
        final class Box { var lines: [String] = [] }
        let box = Box()
        let printBlock: @convention(block) (JSValue) -> Void = { val in
            box.lines.append(val.toString() ?? "")
        }
        ctx.setObject(printBlock, forKeyedSubscript: "print" as NSString)
        let consoleObj = JSValue(newObjectIn: ctx)
        consoleObj?.setObject(printBlock, forKeyedSubscript: "log" as NSString)
        ctx.setObject(consoleObj, forKeyedSubscript: "console" as NSString)
        if let toolURL = Bundle.main.url(forResource: "iide-tools", withExtension: "js"),
           let toolSource = try? String(contentsOf: toolURL, encoding: .utf8) {
            _ = ctx.evaluateScript(toolSource)
        }
        var jsErr: String?
        ctx.exceptionHandler = { _, exc in jsErr = exc?.toString() }
        let val = ctx.evaluateScript(code)
        if let jsErr {
            return EngineRunResult(languageName: language.name, engineName: language.engine.rawValue,
                                   output: "JS Error: \(jsErr)", diagnostics: diagnostics, executedLocally: true)
        }
        var logs = box.lines
        if let val, !val.isUndefined, !val.isNull {
            logs.append("=> \(val.toString() ?? "")")
        }
        return EngineRunResult(languageName: language.name, engineName: language.engine.rawValue,
                               output: logs.isEmpty ? "(выполнено без вывода)" : logs.joined(separator: "\n"),
                               diagnostics: diagnostics, executedLocally: true)
    }
}
