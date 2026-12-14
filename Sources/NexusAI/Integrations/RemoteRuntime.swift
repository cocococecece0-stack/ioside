import Foundation

struct RemoteRuntimeConfig: Codable {
    var baseURL: String = ""
    var tokenAccount: String = "remote-runtime"
}

struct CommandResult: Codable, Sendable {
    let output: String
    let exitCode: Int
    let command: String
}

enum RuntimeError: LocalizedError {
    case notConfigured, invalidURL, http(Int)
    var errorDescription: String? {
        switch self {
        case .notConfigured: "Настройте URL удалённой среды в разделе «Терминал»."
        case .invalidURL: "Некорректный URL удалённой среды."
        case .http(let code): "Удалённая среда вернула HTTP \(code)."
        }
    }
}

struct RemoteRuntime: Sendable {
    let baseURL: String
    let token: String?

    func execute(_ command: String, cwd: String? = nil) async throws -> CommandResult {
        guard !baseURL.isEmpty else { throw RuntimeError.notConfigured }
        guard let url = URL(string: baseURL), ["http", "https"].contains(url.scheme?.lowercased() ?? "") else {
            throw RuntimeError.invalidURL
        }
        guard !command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return CommandResult(output: "", exitCode: 0, command: command)
        }
        var request = URLRequest(url: url.appendingPathComponent("execute"), timeoutInterval: 120)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token, !token.isEmpty { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        request.httpBody = try JSONSerialization.data(withJSONObject: ["command": command, "cwd": cwd ?? ""])
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw RuntimeError.http(-1) }
        guard (200..<300).contains(http.statusCode) else { throw RuntimeError.http(http.statusCode) }
        return try JSONDecoder().decode(CommandResult.self, from: data)
    }
}

/// A safe subset evaluated on-device. It never spawns a process and never
/// escapes the selected project directory.
@MainActor
enum LocalCommandRunner {
    static func run(_ line: String, workspace: WorkspaceStore, provider: ProviderStore) -> String {
        let parts = line.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        guard let command = parts.first else { return "" }
        switch command {
        case "help":
            return "Локальные команды: help, pwd, ls, cat <file>, find <text>, model, provider, clear"
        case "pwd":
            return workspace.projectURL?.path ?? "проект не открыт"
        case "ls":
            return workspace.files.prefix(200).map { workspace.relativePath($0) }.joined(separator: "\n")
        case "cat":
            guard parts.count > 1, let url = resolved(parts[1], workspace: workspace) else { return "файл не найден" }
            return (try? workspace.read(url)) ?? "не удалось прочитать файл"
        case "find":
            guard parts.count > 1 else { return "использование: find <текст>" }
            let hits = workspace.search(parts.dropFirst().joined(separator: " "))
            return hits.prefix(50).map { "\(workspace.relativePath($0.url)):\($0.line) \($0.text)" }.joined(separator: "\n")
        case "model":
            return provider.selectedModel.map { "\($0.providerID)/\($0.id)" } ?? "модель не выбрана"
        case "provider":
            return provider.selectedProviderID
        default:
            return "Неизвестная команда «\(command)». Для системных команд используйте удалённую среду."
        }
    }

    private static func resolved(_ path: String, workspace: WorkspaceStore) -> URL? {
        guard let root = workspace.projectURL else { return nil }
        let candidate = root.appendingPathComponent(path).standardizedFileURL
        let rootPath = root.resolvingSymlinksInPath().standardizedFileURL.path + "/"
        guard candidate.path.hasPrefix(rootPath) else { return nil }
        return workspace.files.first { $0.standardizedFileURL.path == candidate.path }
    }
}

