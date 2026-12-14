import Foundation

enum AgentRole: String, CaseIterable, Identifiable, Sendable {
    case architect, developer, reviewer, tester, researcher

    var id: String { rawValue }
    var title: String {
        switch self {
        case .architect: L10n.architect
        case .developer: L10n.developer
        case .reviewer: L10n.reviewer
        case .tester: L10n.tester
        case .researcher: L10n.researcher
        }
    }

    var system: String {
        switch self {
        case .architect: "Ты архитектор ПО. Изучи проект, найди проблемы и предложи конкретный план. Отвечай только JSON."
        case .developer: "Ты разработчик. Выполняй изменения файлов строго по плану. Отвечай только JSON."
        case .reviewer: "Ты ревьюер. Проверяй изменения, ищи ошибки и опиши их. Отвечай только JSON."
        case .tester: "Ты тестировщик. Предлагай и запускай доступные проверки, честно сообщай о провалах. Отвечай только JSON."
        case .researcher: "Ты исследователь. Анализируй документацию и код, возвращай факты. Отвечай только JSON."
        }
    }
}

struct AgentStep: Identifiable, Sendable {
    let id = UUID()
    var title: String
    var detail: String = ""
    var status: String = "ожидание"
}

struct AgentRun: Identifiable, Sendable {
    let id = UUID()
    var task: String
    var steps: [AgentStep] = []
    var changedFiles: [String] = []
    var report: String = ""
    var finished = false
}

enum AgentTool: String, Sendable {
    case readFile = "read_file"
    case writeFile = "write_file"
    case createFile = "create_file"
    case listDirectory = "list_directory"
    case searchFiles = "search_files"
    case deleteFile = "delete_file"
    case editFile = "edit_file"
    case inspectProject = "inspect_project"
    case inspectFile = "inspect_file"
    case webSearch = "web_search"
    case fetchURL = "fetch_url"
    case runCLI = "run_cli"
    case listDir = "list_dir"
    case searchCode = "search_code"
    case finish = "finish"
}

@MainActor
final class AgentEngine: ObservableObject {
    @Published var runs: [AgentRun] = []
    @Published var isRunning = false
    @Published var errorMessage: String?
    @Published var pendingApproval: (title: String, approve: () -> Void, reject: () -> Void)?

    private let workspace: WorkspaceStore
    private let provider: ProviderStore
    init(workspace: WorkspaceStore, provider: ProviderStore) {
        self.workspace = workspace
        self.provider = provider
    }

    func start(task: String, roles: [AgentRole], autoApprove: Bool) async {
        guard !task.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        isRunning = true
        errorMessage = nil
        defer { isRunning = false }
        var context = "Задача пользователя: \(task)\n\nКонтекст проекта:\n\(projectSummary())"
        var previousReport = ""

        for role in roles {
            var run = AgentRun(task: "\(role.title): \(task)")
            runs.insert(run, at: 0)
            do {
                let client = makeClient()
                let system = role.system + "\n\nФормат ответа: {\"steps\":[{\"title\":\"...\"}],\"tool\":{\"name\":\"...\",\"args\":{\"path\":\"...\",\"text\":\"...\"}},\"final\":\"...\"}. Доступные инструменты: read_file, write_file, edit_file (args: path, find, replace), create_file, list_directory, list_dir, search_files, search_code, delete_file, inspect_project, inspect_file, web_search (args: query), fetch_url (args: url), run_cli (args: command; локальные команды проекта, js <код>, remote <команда>), finish."
                let prompt = "\(system)\n\n\(context)\n\(previousReport.isEmpty ? "" : "Отчёт предыдущего агента: \(previousReport)")"
                let result = try await client.complete(model: provider.selectedModel?.id ?? "", messages: [.init(role: "system", content: prompt), .init(role: "user", content: task)])
                let envelope = AgentJSON.parse(result.text)
                run.steps = envelope.steps.map { AgentStep(title: $0, status: "выполнено") }
                if let call = envelope.tool {
                    let outcome = await apply(call, autoApprove: autoApprove)
                    run.changedFiles = outcome.changedFiles
                    run.steps.append(AgentStep(title: "Инструмент \(call.name.rawValue)", detail: outcome.detail, status: outcome.ok ? "выполнено" : "ошибка"))
                }
                run.report = envelope.final.isEmpty ? result.text : envelope.final
                previousReport = run.report
                context += "\n\nРезультат \(role.title): \(run.report)"
            } catch {
                run.report = "Ошибка агента: \(error.localizedDescription)"
                errorMessage = run.report
            }
            run.finished = true
            if let index = runs.firstIndex(where: { $0.id == run.id }) { runs[index] = run }
        }
    }

    func stop() {
        isRunning = false
        errorMessage = "Выполнение остановлено пользователем."
    }

    private func makeClient() -> LLMClient {
        LLMClient(baseURL: provider.baseURL, apiKey: provider.key() ?? "",
                  headers: provider.headers(for: provider.selectedProviderID))
    }

    private func projectSummary() -> String {
        guard let root = workspace.projectURL else { return "Проект не открыт." }
        let names = workspace.files.prefix(60).map { workspace.relativePath($0) }
        return "Корень: \(root.lastPathComponent)\nФайлы (\(workspace.files.count)):\n\(names.joined(separator: "\n"))"
    }

    private func apply(_ call: ToolCall, autoApprove: Bool) async -> (ok: Bool, detail: String, changedFiles: [String]) {
        let path = call.args["path"] ?? ""
        let target = workspace.projectURL?.appendingPathComponent(path)
        switch call.name {
        case .readFile, .listDirectory, .listDir, .searchFiles, .searchCode, .inspectProject, .inspectFile, .webSearch, .fetchURL, .finish:
            guard let target else { return (false, "Путь вне проекта", []) }
            if call.name == .readFile {
                do { return (true, String(try workspace.read(target).prefix(4000)), []) }
                catch { return (false, error.localizedDescription, []) }
            }
            if call.name == .webSearch {
                let query = call.args["query"] ?? call.args["path"] ?? call.args["q"] ?? ""
                guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    return (false, "web_search: нужен аргумент query", [])
                }
                do {
                    let hits = try await WebAndFileToolKit.webSearch(query: query, limit: 6)
                    let text = hits.map { "\($0.title)\n\($0.snippet)\n\($0.url)" }.joined(separator: "\n\n")
                    return (true, text.isEmpty ? "Ничего не найдено по запросу «\(query)»" : text, [])
                } catch {
                    return (false, "web_search не удался: \(error.localizedDescription)", [])
                }
            }
            if call.name == .fetchURL {
                let urlString = call.args["url"] ?? call.args["path"] ?? ""
                do {
                    let page = try await WebAndFileToolKit.fetchWebPage(urlString: urlString)
                    return (true, String(page.prefix(12000)), [])
                } catch {
                    return (false, "fetch_url не удался: \(error.localizedDescription)", [])
                }
            }
            if call.name == .inspectFile {
                guard let root = workspace.projectURL else { return (false, "Проект не открыт", []) }
                let standardized = target.standardizedFileURL.path
                guard standardized.hasPrefix(root.standardizedFileURL.path + "/") else {
                    return (false, "inspect_file: путь вне проекта", [])
                }
                do {
                    let report = try WebAndFileToolKit.inspectFile(at: target)
                    return (true, "\(report.fileName) · \(report.sizeBytes) B · \(report.lineCount) строк\n\(report.previewText.prefix(4000))", [])
                } catch {
                    return (false, error.localizedDescription, [])
                }
            }
            if call.name == .searchFiles || call.name == .searchCode {
                let hits = workspace.search(path)
                return (true, hits.prefix(20).map { "\(workspace.relativePath($0.url)):\($0.line) \($0.text)" }.joined(separator: "\n"), [])
            }
            if call.name == .inspectProject {
                var byLanguage: [String: Int] = [:]
                for file in workspace.files {
                    let key = LanguageRegistry.detect(forFileURL: file)?.name ?? "Текст/прочее"
                    byLanguage[key, default: 0] += 1
                }
                let breakdown = byLanguage.sorted { $0.value > $1.value }
                    .map { "\($0.key): \($0.value)" }.joined(separator: ", ")
                return (true, "Файлов: \(workspace.files.count)\nПо языкам: \(breakdown)", [])
            }
            let list = workspace.files.prefix(80).map { workspace.relativePath($0) }
            return (true, list.joined(separator: "\n"), [])

        case .writeFile, .createFile, .deleteFile, .editFile, .runCLI:
            guard let target else { return (false, "Путь вне проекта", []) }
            let description: String
            if call.name == .deleteFile {
                description = "Удалить \(path)?"
            } else if call.name == .runCLI {
                description = "Выполнить CLI-команду: \(call.args["command"] ?? call.args["path"] ?? "")?"
            } else {
                description = "Изменить \(path)?"
            }
            if !autoApprove {
                let approved = await withCheckedContinuation { continuation in
                    pendingApproval = (description, { continuation.resume(returning: true) }, { continuation.resume(returning: false) })
                }
                pendingApproval = nil
                guard approved else { return (false, "Пользователь отклонил операцию", []) }
            }
            do {
                if call.name == .runCLI {
                    let command = call.args["command"] ?? call.args["path"] ?? ""
                    guard !command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                        return (false, "run_cli: нужен аргумент command", [])
                    }
                    let workspaceRef = workspace
                    let runner = MultiEngineCLIRunner(projectRootProvider: { workspaceRef.projectURL })
                    let result = await runner.run(command)
                    workspace.refresh()
                    return (result.isError ? false : true,
                            "[\(result.engine)] \(result.output)",
                            [])
                }
                if call.name == .editFile {
                    let find = call.args["find"] ?? ""
                    let replace = call.args["replace"] ?? ""
                    guard !find.isEmpty else { return (false, "edit_file: нужен аргумент find", []) }
                    let current = try workspace.read(target)
                    guard current.contains(find) else { return (false, "Фрагмент для замены не найден в \(path)", []) }
                    var updated = current
                    if let range = updated.range(of: find) {
                        updated.replaceSubrange(range, with: replace)
                    }
                    try workspace.save(updated, to: target)
                    return (true, "Заменён фрагмент в \(path)", [path])
                }
                if call.name == .deleteFile {
                    try workspace.delete(target)
                    return (true, "Файл удалён", [path])
                }
                let text = call.args["text"] ?? ""
                if FileManager.default.fileExists(atPath: target.path) {
                    try workspace.save(text, to: target)
                } else {
                    _ = try workspace.createFile(named: (target.lastPathComponent as NSString).lastPathComponent,
                                                  in: target.deletingLastPathComponent())
                    try workspace.save(text, to: target)
                }
                return (true, "Записано \(text.count) символов", [path])
            } catch {
                return (false, error.localizedDescription, [])
            }
        }
    }
}

struct ToolCall: Sendable {
    let name: AgentTool
    let args: [String: String]
}

enum AgentJSON {
    struct Parsed {
        var steps: [String] = []
        var tool: ToolCall?
        var final: String = ""
    }

    static func parse(_ text: String) -> Parsed {
        var result = Parsed()
        guard let data = extractObject(text)?.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            result.final = text
            return result
        }
        if let steps = object["steps"] as? [[String: Any]] {
            result.steps = steps.compactMap { $0["title"] as? String }
        }
        if let tool = object["tool"] as? [String: Any],
           let name = tool["name"] as? String,
           let kind = AgentTool(rawValue: name) {
            var args: [String: String] = [:]
            if let raw = tool["args"] as? [String: Any] {
                for (key, value) in raw { args[key] = "\(value)" }
            }
            result.tool = ToolCall(name: kind, args: args)
        }
        result.final = object["final"] as? String ?? ""
        return result
    }

    /// Extracts the first balanced JSON object from a model response.
    static func extractObject(_ text: String) -> String? {
        guard let start = text.firstIndex(of: "{") else { return nil }
        var depth = 0
        var inString = false
        var escaped = false
        for index in text[start...].indices {
            let char = text[index]
            if inString {
                if escaped { escaped = false }
                else if char == "\\" { escaped = true }
                else if char == "\"" { inString = false }
                continue
            }
            if char == "\"" { inString = true }
            else if char == "{" { depth += 1 }
            else if char == "}" {
                depth -= 1
                if depth == 0 { return String(text[start...index]) }
            }
        }
        return nil
    }
}
