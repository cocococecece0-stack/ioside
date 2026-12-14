import Foundation
import JavaScriptCore
import Combine

struct MultiEngineCLIResult: Identifiable, Equatable {
    let id = UUID()
    let command: String
    let output: String
    let isError: Bool
    let engine: String
    let timestamp: Date
}

struct RemoteRunnerEndpoint: Codable, Equatable {
    var urlString: String
    var bearerToken: String
    var enabled: Bool

    static let none = RemoteRunnerEndpoint(urlString: "", bearerToken: "", enabled: false)
}

private final class JSConsoleBox {
    var lines: [String] = []
}

/// Multi-engine CLI for IIde:
/// - LOCAL: file/text commands over the active project (Swift),
/// - JS: JavaScriptCore expressions/scripts on-device (`js <code>`),
/// - REMOTE: optional external HTTP runner (`remote <command>`).
/// iOS cannot spawn bash/gcc/python locally, so heavy runtimes are
/// delegated to the remote runner when one is connected.
@MainActor
final class MultiEngineCLIRunner: ObservableObject {
    @Published var currentSubpath: String = ""
    @Published var logs: [MultiEngineCLIResult] = []
    @Published var remoteEndpoint: RemoteRunnerEndpoint
    @Published var isBusy: Bool = false
    @Published var commandHistory: [String] = []

    private let projectRootProvider: () -> URL?
    private let fm = FileManager.default
    private let storageKey = "iide.multi_cli.remote.v1"
    private let tokenAccount = "cli.remoteToken"

    init(projectRootProvider: @escaping () -> URL?) {
        self.projectRootProvider = projectRootProvider
        if let raw = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode(RemoteRunnerEndpoint.self, from: raw) {
            self.remoteEndpoint = decoded
        } else {
            self.remoteEndpoint = .none
        }
        if let token = try? KeychainStore.load(account: tokenAccount), !token.isEmpty {
            self.remoteEndpoint.bearerToken = token
        }
    }

    func updateRemoteEndpoint(_ endpoint: RemoteRunnerEndpoint) {
        self.remoteEndpoint = endpoint
        if endpoint.bearerToken.isEmpty {
            try? KeychainStore.delete(account: tokenAccount)
        } else {
            try? KeychainStore.save(endpoint.bearerToken, account: tokenAccount)
        }
        var persisted = endpoint
        persisted.bearerToken = ""
        if let data = try? JSONEncoder().encode(persisted) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    var activeEngineSummary: String {
        if remoteEndpoint.enabled, !remoteEndpoint.urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Swift + JS + Remote"
        }
        return "Swift + JS (Local)"
    }

    var environmentBadgeText: String { activeEngineSummary }

    @discardableResult
    func run(_ rawLine: String) async -> MultiEngineCLIResult {
        let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return MultiEngineCLIResult(command: "", output: "", isError: false, engine: "LOCAL", timestamp: Date())
        }
        commandHistory.append(trimmed)

        isBusy = true
        defer { isBusy = false }

        if trimmed == "js" || trimmed.hasPrefix("js ") {
            let script = String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            let res = runJavaScriptEngine(script: script, originalCommand: trimmed)
            appendLog(res)
            return res
        }

        if trimmed == "remote" || trimmed.hasPrefix("remote ") {
            let cmd = String(trimmed.dropFirst(6)).trimmingCharacters(in: .whitespaces)
            let res = await runRemoteCommand(cmd, originalCommand: trimmed)
            appendLog(res)
            return res
        }

        let tokens = tokenize(trimmed)
        let verb = tokens.first?.lowercased() ?? ""
        let args = Array(tokens.dropFirst())

        if verb == "clear" {
            logs.removeAll()
            return MultiEngineCLIResult(command: trimmed, output: "", isError: false, engine: "LOCAL", timestamp: Date())
        }

        let res: MultiEngineCLIResult
        do {
            let out = try executeFileCommand(verb: verb, args: args)
            res = MultiEngineCLIResult(command: trimmed, output: out, isError: false, engine: "LOCAL", timestamp: Date())
        } catch {
            res = MultiEngineCLIResult(command: trimmed, output: error.localizedDescription, isError: true, engine: "LOCAL", timestamp: Date())
        }
        appendLog(res)
        return res
    }

    private func appendLog(_ result: MultiEngineCLIResult) {
        logs.append(result)
        if logs.count > 300 { logs.removeFirst(logs.count - 300) }
    }

    // MARK: - JavaScriptCore engine

    private func runJavaScriptEngine(script: String, originalCommand: String) -> MultiEngineCLIResult {
        guard !script.isEmpty else {
            return MultiEngineCLIResult(
                command: originalCommand,
                output: "Укажите JS-код после 'js', например: js [1,2,3].map(x => x * 10)",
                isError: true, engine: "JS", timestamp: Date())
        }
        guard let ctx = JSContext() else {
            return MultiEngineCLIResult(
                command: originalCommand, output: "Не удалось инициализировать JSContext",
                isError: true, engine: "JS", timestamp: Date())
        }

        let box = JSConsoleBox()
        let logFn: @convention(block) (JSValue) -> Void = { val in
            box.lines.append(val.toString() ?? "")
        }
        ctx.setObject(logFn, forKeyedSubscript: "print" as NSString)
        let consoleObj = JSValue(newObjectIn: ctx)
        consoleObj?.setObject(logFn, forKeyedSubscript: "log" as NSString)
        ctx.setObject(consoleObj, forKeyedSubscript: "console" as NSString)

        // Expose the active project's file list as `projectFiles` (relative paths).
        if let root = projectRootProvider() {
            let files = collectFiles(under: root).prefix(500).map {
                $0.path.replacingOccurrences(of: root.standardizedFileURL.path + "/", with: "")
            }
            if let data = try? JSONSerialization.data(withJSONObject: Array(files)),
               let json = String(data: data, encoding: .utf8) {
                _ = ctx.evaluateScript("var projectFiles = \(json);")
            }
        }

        // Bundled JS toolkit (iideLineStats, iideSlugify, iideProjectSummary, ...)
        if let toolURL = Bundle.main.url(forResource: "iide-tools", withExtension: "js"),
           let toolSource = try? String(contentsOf: toolURL, encoding: .utf8) {
            _ = ctx.evaluateScript(toolSource)
        }

        var runtimeError: String?
        ctx.exceptionHandler = { _, exception in
            runtimeError = exception?.toString() ?? "Ошибка выполнения JS"
        }

        let resultVal = ctx.evaluateScript(script)
        if let err = runtimeError {
            return MultiEngineCLIResult(command: originalCommand, output: err, isError: true, engine: "JS", timestamp: Date())
        }
        var parts = box.lines
        if let value = resultVal, !value.isUndefined, !value.isNull {
            parts.append(value.toString() ?? "")
        }
        let finalOut = parts.isEmpty ? "(undefined)" : parts.joined(separator: "\n")
        return MultiEngineCLIResult(command: originalCommand, output: finalOut, isError: false, engine: "JS", timestamp: Date())
    }

    // MARK: - Remote runner

    private func runRemoteCommand(_ command: String, originalCommand: String) async -> MultiEngineCLIResult {
        let endpoint = remoteEndpoint.urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard remoteEndpoint.enabled, !endpoint.isEmpty, let url = URL(string: endpoint) else {
            return MultiEngineCLIResult(
                command: originalCommand,
                output: "Внешний сервер не подключён. Укажите URL в настройках CLI ниже или используйте локальные команды и 'js <код>'.",
                isError: true, engine: "REMOTE", timestamp: Date())
        }
        guard !command.isEmpty else {
            return MultiEngineCLIResult(
                command: originalCommand, output: "Укажите команду после 'remote'",
                isError: true, engine: "REMOTE", timestamp: Date())
        }
        do {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 60
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            if !remoteEndpoint.bearerToken.isEmpty {
                req.setValue("Bearer \(remoteEndpoint.bearerToken)", forHTTPHeaderField: "Authorization")
            }
            req.httpBody = try JSONSerialization.data(withJSONObject: [
                "command": command,
                "path": currentSubpath.isEmpty ? "/" : currentSubpath
            ])
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            let body = String(data: data, encoding: .utf8) ?? ""
            guard (200...299).contains(code) else {
                return MultiEngineCLIResult(command: originalCommand, output: "HTTP \(code): \(body)",
                                            isError: true, engine: "REMOTE", timestamp: Date())
            }
            // Friendlier extraction if the server returns structured output.
            if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let output = object["output"] as? String {
                let exitCode = (object["exitCode"] as? Int) ?? 0
                return MultiEngineCLIResult(command: originalCommand,
                                            output: output.isEmpty ? "(пустой вывод, exit \(exitCode))" : output,
                                            isError: exitCode != 0, engine: "REMOTE", timestamp: Date())
            }
            return MultiEngineCLIResult(command: originalCommand,
                                        output: body.isEmpty ? "(пустой ответ сервера)" : body,
                                        isError: false, engine: "REMOTE", timestamp: Date())
        } catch {
            return MultiEngineCLIResult(command: originalCommand, output: "Ошибка соединения с сервером: \(error.localizedDescription)",
                                        isError: true, engine: "REMOTE", timestamp: Date())
        }
    }

    // MARK: - Local file commands

    private func cwdURL(root: URL) throws -> URL {
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let clean = currentSubpath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let target = clean.isEmpty ? root : root.appendingPathComponent(clean, isDirectory: true)
        try fm.createDirectory(at: target, withIntermediateDirectories: true)
        return target
    }

    private func safePath(_ raw: String, cwd: URL, root: URL) throws -> URL {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let candidate: URL
        if trimmed.hasPrefix("/") {
            candidate = root.appendingPathComponent(String(trimmed.drop(while: { $0 == "/" })))
        } else {
            candidate = cwd.appendingPathComponent(trimmed)
        }
        let std = candidate.standardizedFileURL
        let rootPath = root.standardizedFileURL.path
        guard std.path == rootPath || std.path.hasPrefix(rootPath + "/") else {
            throw CLIError("Путь выходит за пределы проекта")
        }
        return std
    }

    private struct CLIError: LocalizedError {
        let message: String
        init(_ message: String) { self.message = message }
        var errorDescription: String? { message }
    }

    private func executeFileCommand(verb: String, args: [String]) throws -> String {
        guard let root = projectRootProvider() else {
            throw CLIError("Нет активного проекта")
        }
        let cwd = try cwdURL(root: root)

        switch verb {
        case "help":
            return """
            Локальные команды IIde CLI (внутри активного проекта):
              pwd, ls [путь], cd <путь>, cat <файл>, head <файл> [N], tail <файл> [N]
              touch <файл>, mkdir <папка>, write <файл> <текст>, append <файл> <текст>
              rm [-r] <путь>, cp <откуда> <куда>, mv <откуда> <куда>
              grep <текст> [путь], find [имя], tree, wc [файл], stat <файл>
              jsonfmt <файл>, lint <файл>, clear
              js <код>            — JavaScriptCore прямо на iPhone
              remote <команда>    — удалённый сервер (если подключён)
              server status|connect|disconnect
            """
        case "pwd":
            return currentSubpath.isEmpty ? "/" : "/\(currentSubpath)"
        case "ls":
            let target: URL
            if let firstArg = args.first {
                target = try safePath(firstArg, cwd: cwd, root: root)
            } else {
                target = cwd
            }
            let items = try fm.contentsOfDirectory(at: target, includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey], options: [.skipsHiddenFiles])
            if items.isEmpty { return "(пусто)" }
            return items.sorted { a, b in
                let aDir = (try? a.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                let bDir = (try? b.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                if aDir != bDir { return aDir && !bDir }
                return a.lastPathComponent.localizedCaseInsensitiveCompare(b.lastPathComponent) == .orderedAscending
            }.map { url in
                let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                if isDir { return "[dir]  \(url.lastPathComponent)/" }
                let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                return "[file] \(url.lastPathComponent) (\(size) B)"
            }.joined(separator: "\n")
        case "cd":
            let arg = args.first ?? "/"
            if arg == "/" { currentSubpath = ""; return "/" }
            if arg == ".." {
                currentSubpath = currentSubpath.split(separator: "/").dropLast().joined(separator: "/")
                return currentSubpath.isEmpty ? "/" : "/\(currentSubpath)"
            }
            let target = try safePath(arg, cwd: cwd, root: root)
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: target.path, isDirectory: &isDir), isDir.boolValue else {
                throw CLIError("Папка не найдена: \(arg)")
            }
            let rootPath = root.standardizedFileURL.path
            currentSubpath = target.standardizedFileURL.path.replacingOccurrences(of: rootPath, with: "")
                .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            return currentSubpath.isEmpty ? "/" : "/\(currentSubpath)"
        case "cat":
            guard let name = args.first else { throw CLIError("Укажите файл") }
            let url = try safePath(name, cwd: cwd, root: root)
            let content = try String(contentsOf: url, encoding: .utf8)
            return content.isEmpty ? "(пустой файл)" : content
        case "head", "tail":
            guard let name = args.first else { throw CLIError("Укажите файл") }
            let count = args.count >= 2 ? Int(args[1]) ?? 10 : 10
            let url = try safePath(name, cwd: cwd, root: root)
            let lines = try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n")
            let slice = verb == "head" ? Array(lines.prefix(count)) : Array(lines.suffix(count))
            return slice.joined(separator: "\n")
        case "touch":
            guard let name = args.first else { throw CLIError("Укажите имя файла") }
            let url = try safePath(name, cwd: cwd, root: root)
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            if !fm.fileExists(atPath: url.path) { fm.createFile(atPath: url.path, contents: Data()) }
            return "Создан файл \(url.lastPathComponent)"
        case "mkdir":
            guard let name = args.first else { throw CLIError("Укажите имя папки") }
            let url = try safePath(name, cwd: cwd, root: root)
            try fm.createDirectory(at: url, withIntermediateDirectories: true)
            return "Создана папка \(url.lastPathComponent)"
        case "write":
            guard args.count >= 2 else { throw CLIError("Формат: write <файл> <текст>") }
            let url = try safePath(args[0], cwd: cwd, root: root)
            let text = args.dropFirst().joined(separator: " ")
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: url, atomically: true, encoding: .utf8)
            return "Сохранено в \(url.lastPathComponent)"
        case "append":
            guard args.count >= 2 else { throw CLIError("Формат: append <файл> <текст>") }
            let url = try safePath(args[0], cwd: cwd, root: root)
            let text = args.dropFirst().joined(separator: " ")
            let prev = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
            try (prev.isEmpty ? text : "\(prev)\n\(text)").write(to: url, atomically: true, encoding: .utf8)
            return "Дописано в \(url.lastPathComponent)"
        case "rm":
            let recursive = args.contains("-r") || args.contains("-rf")
            guard let targetArg = args.first(where: { !$0.hasPrefix("-") }) else {
                throw CLIError("Укажите путь")
            }
            let url = try safePath(targetArg, cwd: cwd, root: root)
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else {
                throw CLIError("Не найдено: \(targetArg)")
            }
            if isDir.boolValue && !recursive {
                throw CLIError("Используйте rm -r для папки")
            }
            try fm.removeItem(at: url)
            return "Удалено \(url.lastPathComponent)"
        case "cp":
            guard args.count >= 2 else { throw CLIError("Формат: cp <откуда> <куда>") }
            let src = try safePath(args[0], cwd: cwd, root: root)
            let dst = try safePath(args[1], cwd: cwd, root: root)
            try fm.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
            if fm.fileExists(atPath: dst.path) { try fm.removeItem(at: dst) }
            try fm.copyItem(at: src, to: dst)
            return "Скопировано в \(dst.lastPathComponent)"
        case "mv":
            guard args.count >= 2 else { throw CLIError("Формат: mv <откуда> <куда>") }
            let src = try safePath(args[0], cwd: cwd, root: root)
            let dst = try safePath(args[1], cwd: cwd, root: root)
            try fm.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
            if fm.fileExists(atPath: dst.path) { try fm.removeItem(at: dst) }
            try fm.moveItem(at: src, to: dst)
            return "Перемещено в \(dst.lastPathComponent)"
        case "find":
            let needle = (args.first ?? "").lowercased()
            let files = collectFiles(under: cwd)
            let matches = files.map { $0.path.replacingOccurrences(of: root.standardizedFileURL.path + "/", with: "") }
                .filter { needle.isEmpty || $0.lowercased().contains(needle) }
            return matches.isEmpty ? "(нет совпадений)" : matches.joined(separator: "\n")
        case "grep":
            guard let query = args.first, !query.isEmpty else {
                throw CLIError("Формат: grep <текст> [путь]")
            }
            let base = args.count >= 2 ? try safePath(args[1], cwd: cwd, root: root) : cwd
            var hits: [String] = []
            for file in collectFiles(under: base).prefix(300) {
                guard let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
                let rel = file.path.replacingOccurrences(of: root.standardizedFileURL.path + "/", with: "")
                for (i, line) in text.components(separatedBy: .newlines).enumerated() {
                    if line.localizedCaseInsensitiveContains(query) {
                        hits.append("\(rel):\(i + 1): \(line)")
                        if hits.count >= 100 { break }
                    }
                }
                if hits.count >= 100 { break }
            }
            return hits.isEmpty ? "(ничего не найдено)" : hits.joined(separator: "\n")
        case "tree":
            let files = collectFiles(under: cwd)
            if files.isEmpty { return "(пусто)" }
            return files.prefix(200).map { $0.path.replacingOccurrences(of: cwd.standardizedFileURL.path + "/", with: "") }
                .joined(separator: "\n")
        case "wc":
            if let name = args.first {
                let url = try safePath(name, cwd: cwd, root: root)
                return wcText(url)
            }
            let files = collectFiles(under: cwd)
            return "Файлов: \(files.count)\n" + files.prefix(20).map { wcText($0) }.joined(separator: "\n")
        case "stat":
            guard let name = args.first else { throw CLIError("Укажите файл") }
            let url = try safePath(name, cwd: cwd, root: root)
            let values = try url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey, .isDirectoryKey])
            let modified = values.contentModificationDate.map { DateFormatter.localizedString(from: $0, dateStyle: .medium, timeStyle: .short) } ?? "—"
            return "Путь: \(url.path)\nРазмер: \(values.fileSize ?? 0) B\nТип: \((values.isDirectory ?? false) ? "папка" : "файл")\nИзменён: \(modified)"
        case "jsonfmt":
            guard let name = args.first else { throw CLIError("Формат: jsonfmt <файл>") }
            let url = try safePath(name, cwd: cwd, root: root)
            let data = try Data(contentsOf: url)
            let object = try JSONSerialization.jsonObject(with: data)
            let pretty = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
            try pretty.write(to: url, options: .atomic)
            return String(data: pretty, encoding: .utf8) ?? "(ошибка форматирования)"
        case "lint":
            guard let name = args.first else { throw CLIError("Укажите файл") }
            let url = try safePath(name, cwd: cwd, root: root)
            let text = try String(contentsOf: url, encoding: .utf8)
            let spec = LanguageRegistry.detect(forFileURL: url)
            let stats = LanguageRegistry.lint(text, spec: spec)
            var lines = ["Язык: \(spec?.name ?? "не определён")", "Строк: \(stats.lineCount), пустых нет: \(stats.nonEmptyLines), TODO: \(stats.todoCount)"]
            lines.append(contentsOf: stats.warnings.isEmpty ? ["Предупреждений нет (локальная эвристика)."] : stats.warnings.map { "Предупреждение: \($0)" })
            let native = NativeCoreBridge.analyze(text)
            lines.append("NativeCore (C++): строк \(native.lineCount), слов \(native.wordCount), баланс скобок {}=\(native.braceBalance) ()=\(native.parenBalance) []=\(native.bracketBalance)")
            let hub = MultiLanguageEngineHub.language(forFileURL: url)
            let hubDiags = MultiLanguageEngineHub.analyze(code: text, language: hub)
            lines.append("Hub \(hub.engine.rawValue): диагностик \(hubDiags.count)")
            return lines.joined(separator: "\n")
        case "server":
            let sub = (args.first ?? "status").lowercased()
            switch sub {
            case "status":
                return "Сервер: \(remoteEndpoint.enabled ? "подключён" : "отключён")\nURL: \(remoteEndpoint.urlString.isEmpty ? "(не задан)" : remoteEndpoint.urlString)\nДвижок: \(activeEngineSummary)"
            case "connect":
                guard !remoteEndpoint.urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    return "Сначала укажите URL сервера в настройках CLI ниже."
                }
                remoteEndpoint.enabled = true
                updateRemoteEndpoint(remoteEndpoint)
                return "Сервер подключён: \(remoteEndpoint.urlString)"
            case "disconnect":
                remoteEndpoint.enabled = false
                updateRemoteEndpoint(remoteEndpoint)
                return "Сервер отключён. Локальные команды и 'js' продолжают работать."
            default:
                throw CLIError("Формат: server status|connect|disconnect")
            }
        default:
            throw CLIError("Команда '\(verb)' не найдена. Введите 'help', 'js <код>' или 'remote <команда>'.")
        }
    }

    private func wcText(_ url: URL) -> String {
        let text = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        let lines = text.isEmpty ? 0 : text.components(separatedBy: "\n").count
        let words = text.split(whereSeparator: { $0.isWhitespace }).count
        return "\(lines) строк, \(words) слов, \(text.count) симв. — \(url.lastPathComponent)"
    }

    private func collectFiles(under dir: URL) -> [URL] {
        guard let enumerator = fm.enumerator(at: dir, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else {
            return []
        }
        var out: [URL] = []
        while let next = enumerator.nextObject() as? URL {
            let isDir = (try? next.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if !isDir { out.append(next) }
        }
        return out.sorted { $0.path.localizedCaseInsensitiveCompare($1.path) == .orderedAscending }
    }

    private func tokenize(_ line: String) -> [String] {
        var result: [String] = []
        var buf = ""
        var quote: Character?
        for ch in line {
            if let q = quote {
                if ch == q { quote = nil } else { buf.append(ch) }
            } else if ch == "\"" || ch == "'" {
                quote = ch
            } else if ch.isWhitespace {
                if !buf.isEmpty { result.append(buf); buf = "" }
            } else {
                buf.append(ch)
            }
        }
        if !buf.isEmpty { result.append(buf) }
        return result
    }
}
