import Foundation

struct LLMMessage: Sendable, Codable {
    let role: String
    let content: String
}

struct LLMResult: Sendable {
    var text: String
    var reasoning: String
    var finishReason: String?
    var usage: [String: Int]?
}

/// Provider-agnostic OpenAI-compatible transport. Provider specifics live in
/// ProviderStore (URL, headers, credentials), so adding a provider needs no UI changes.
struct LLMClient: Sendable {
    let baseURL: String
    let apiKey: String
    let headers: [String: String]
    var temperature: Double = 0.3
    var maxTokens: Int? = nil

    static func validatedBaseURL(_ value: String) -> URL? {
        guard let url = URL(string: value), let scheme = url.scheme?.lowercased(), let host = url.host?.lowercased(),
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil else { return nil }
        if scheme == "https" { return url }
        if scheme == "http", ["localhost", "127.0.0.1", "::1"].contains(host) { return url }
        return nil
    }

    func complete(model: String, messages: [LLMMessage], stream: Bool = true,
                  onDelta: (@Sendable (String) -> Void)? = nil) async throws -> LLMResult {
        guard let base = Self.validatedBaseURL(baseURL) else { throw ProviderError.invalidURL }
        guard !apiKey.isEmpty else { throw ProviderError.missingCredential }
        let endpoint = base.appendingPathComponent("chat/completions")
        var request = URLRequest(url: endpoint, timeoutInterval: 180)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(stream ? "text/event-stream" : "application/json", forHTTPHeaderField: "Accept")
        for (name, value) in headers {
            guard name.lowercased() != "authorization" else { continue }
            request.setValue(value, forHTTPHeaderField: name)
        }
        var body: [String: Any] = [
            "model": model,
            "messages": messages.map { ["role": $0.role, "content": $0.content] },
            "stream": stream,
            "temperature": temperature
        ]
        if let maxTokens { body["max_tokens"] = maxTokens }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        if !stream {
            let (data, response) = try await URLSession.shared.data(for: request)
            try check(response)
            let decoded = try JSONDecoder().decode(StreamResponse.self, from: data)
            let choice = decoded.choices.first
            return LLMResult(text: choice?.message?.content ?? "", reasoning: choice?.message?.reasoning ?? "",
                             finishReason: choice?.finishReason, usage: decoded.usage)
        }

        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        try check(response)
        var text = ""
        var reasoning = ""
        var finish: String?
        var usage: [String: Int]?
        for try await line in bytes.lines {
            guard line.hasPrefix("data:") else { continue }
            let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
            if payload == "[DONE]" { break }
            guard let data = payload.data(using: .utf8) else { continue }
            guard let event = try? JSONDecoder().decode(StreamResponse.self, from: data) else { continue }
            usage = event.usage ?? usage
            guard let choice = event.choices.first else { continue }
            finish = choice.finishReason ?? finish
            if let delta = choice.delta?.content, !delta.isEmpty {
                text += delta
                onDelta?(delta)
            }
            if let thought = choice.delta?.reasoning, !thought.isEmpty {
                reasoning += thought
            }
        }
        guard !text.isEmpty else { throw ProviderError.emptyResponse }
        return LLMResult(text: text, reasoning: reasoning, finishReason: finish, usage: usage)
    }

    private func check(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw ProviderError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else { throw ProviderError.httpStatus(http.statusCode) }
    }
}

private struct StreamResponse: Decodable {
    struct Choice: Decodable {
        struct Message: Decodable {
            let content: String?
            let reasoning: String?
        }
        struct Delta: Decodable {
            let content: String?
            let reasoning: String?
        }
        let delta: Delta?
        let message: Message?
        let finishReason: String?
        enum CodingKeys: String, CodingKey {
            case delta, message
            case finishReason = "finish_reason"
        }
    }
    let choices: [Choice]
    let usage: [String: Int]?
}
