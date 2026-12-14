import Foundation

struct MCPServerConfig: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var url: String
    var token: String?
}

struct MCPTool: Identifiable, Hashable {
    var id: String { name }
    let name: String
    let description: String?
}

enum MCPError: LocalizedError {
    case invalidURL, rpc(String), http(Int)
    var errorDescription: String? {
        switch self {
        case .invalidURL: "Некорректный URL MCP-сервера."
        case .rpc(let message): "MCP: \(message)"
        case .http(let code): "MCP вернул HTTP \(code)."
        }
    }
}

/// Minimal MCP Streamable-HTTP/JSON-RPC client. Servers are external processes;
/// the app never executes third-party code in-process.
struct MCPClient: Sendable {
    let server: MCPServerConfig

    func tools() async throws -> [MCPTool] {
        let response = try await rpc(method: "tools/list", params: [:])
        guard let result = response["result"] as? [String: Any],
              let list = result["tools"] as? [[String: Any]] else { return [] }
        return list.compactMap { item in
            guard let name = item["name"] as? String else { return nil }
            return MCPTool(name: name, description: item["description"] as? String)
        }
    }

    func call(name: String, arguments: [String: String]) async throws -> String {
        let response = try await rpc(method: "tools/call", params: ["name": name, "arguments": arguments as [String: Any]])
        if let error = response["error"] as? [String: Any] {
            throw MCPError.rpc(error["message"] as? String ?? "неизвестная ошибка")
        }
        guard let result = response["result"] as? [String: Any] else { return "" }
        if let content = result["content"] as? [[String: Any]] {
            return content.compactMap { $0["text"] as? String }.joined(separator: "\n")
        }
        return String(describing: result)
    }

    private func rpc(method: String, params: [String: Any]) async throws -> [String: Any] {
        guard let url = URL(string: server.url), ["http", "https"].contains(url.scheme?.lowercased() ?? "") else {
            throw MCPError.invalidURL
        }
        var request = URLRequest(url: url, timeoutInterval: 45)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
        if let token = server.token, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "jsonrpc": "2.0", "id": UUID().uuidString, "method": method, "params": params
        ])
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw MCPError.http(-1) }
        guard (200..<300).contains(http.statusCode) else { throw MCPError.http(http.statusCode) }
        // Some MCP transports answer with SSE frames; take the first data line.
        var payload = data
        if let text = String(data: data, encoding: .utf8), text.contains("data:"),
           let line = text.split(separator: "\n").first(where: { $0.hasPrefix("data:") }) {
            payload = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces).data(using: .utf8) ?? data
        }
        return try JSONSerialization.jsonObject(with: payload) as? [String: Any] ?? [:]
    }
}
