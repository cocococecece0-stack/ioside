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
        var request = URLRequest(url: endpoint, timeoutInterval: stream ? 600 : 180)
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
            if let streamError = Self.streamError(in: data) { throw streamError }
            let decoded = try JSONDecoder().decode(StreamResponse.self, from: data)
            let choice = decoded.choices.first
            let text = choice?.message?.content ?? ""
            let reasoning = choice?.message?.reasoning ?? ""
            let hasToolCalls = !(choice?.message?.toolCallNames?.isEmpty ?? true)
            if text.isEmpty, reasoning.isEmpty, hasToolCalls {
                return LLMResult(text: "(модель вернула вызов инструмента без текста)",
                                 reasoning: reasoning, finishReason: choice?.finishReason, usage: decoded.usage)
            }
            guard !text.isEmpty || !reasoning.isEmpty else { throw ProviderError.emptyResponse }
            return LLMResult(text: text.isEmpty ? reasoning : text, reasoning: reasoning,
                             finishReason: choice?.finishReason, usage: decoded.usage)
        }

        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        try check(response)
        var text = ""
        var reasoning = ""
        var finish: String?
        var usage: [String: Int]?
        var sawAnyData = false
        var sawToolCall = false
        for try await rawLine in bytes.lines {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix(":") { continue }
            // SSE frames carry a "data:" prefix; some routers send raw JSON lines.
            let payload: String
            if line.hasPrefix("data:") {
                payload = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("{") {
                payload = line
            } else {
                continue
            }
            if payload == "[DONE]" { break }
            guard let data = payload.data(using: .utf8) else { continue }
            if let streamError = Self.streamError(in: data) { throw streamError }
            guard let event = try? JSONDecoder().decode(StreamResponse.self, from: data) else {
                // Undecodable chunk (keep-alive garbage etc.): skip, don't die.
                continue
            }
            sawAnyData = true
            usage = event.usage ?? usage
            guard let choice = event.choices.first else { continue }
            finish = choice.finishReason ?? finish
            if let names = choice.delta?.toolCallNames, !names.isEmpty { sawToolCall = true }
            if let delta = choice.delta?.content, !delta.isEmpty {
                text += delta
                onDelta?(delta)
            }
            if let thought = choice.delta?.reasoning, !thought.isEmpty {
                reasoning += thought
            }
            if let messageText = choice.message?.content, !messageText.isEmpty, text.isEmpty {
                text = messageText
                onDelta?(messageText)
            }
        }
        if text.isEmpty, !reasoning.isEmpty {
            return LLMResult(text: reasoning, reasoning: reasoning, finishReason: finish, usage: usage)
        }
        if text.isEmpty, sawToolCall {
            return LLMResult(text: "(модель вернула вызов инструмента без текстового ответа — выполните задачу во вкладке «Агенты»)",
                             reasoning: reasoning, finishReason: finish, usage: usage)
        }
        guard !text.isEmpty else {
            // Only a truly empty stream is an error; reasoning/tool-only
            // streams above returned a result instead of failing.
            _ = sawAnyData
            throw ProviderError.emptyResponse
        }
        return LLMResult(text: text, reasoning: reasoning, finishReason: finish, usage: usage)
    }

    static func streamError(in data: Data) -> ProviderError? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let error = object["error"] else { return nil }
        if let message = error as? String, !message.isEmpty {
            return .streamMessage(message)
        }
        if let dict = error as? [String: Any], let message = dict["message"] as? String, !message.isEmpty {
            return .streamMessage(message)
        }
        return nil
    }

    private func check(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw ProviderError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else { throw ProviderError.httpStatus(http.statusCode) }
    }
}

/// Flexible decoding of the many shapes OpenAI-compatible routers use:
/// `content` as a plain string or as `[{type:"text", text:"..."}]` parts,
/// reasoning under `reasoning` or `reasoning_content`, plus tool calls.
private struct FlexibleContent: Decodable {
    let content: String?
    let reasoning: String?
    let toolCallNames: [String]?

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: FlexibleContent.CodingKeys.self)
        if let string = try? container.decode(String.self, forKey: .content) {
            content = string
        } else if let parts = try? container.decode([ContentPart].self, forKey: .content) {
            content = parts.map { $0.text ?? $0.content ?? "" }.joined()
        } else {
            content = nil
        }
        reasoning = (try? container.decode(String.self, forKey: .reasoning))
            ?? (try? container.decode(String.self, forKey: .reasoningContent))
        if let calls = try? container.decode([ToolCallPart].self, forKey: .toolCalls) {
            toolCallNames = calls.map { $0.function?.name ?? $0.name ?? "tool" }
        } else {
            toolCallNames = nil
        }
    }

    enum CodingKeys: String, CodingKey {
        case content, reasoning, toolCalls = "tool_calls"
        case reasoningContent = "reasoning_content"
    }

    struct ContentPart: Decodable {
        let type: String?
        let text: String?
        let content: String?
    }

    struct ToolCallPart: Decodable {
        let name: String?
        let function: FunctionPart?
        struct FunctionPart: Decodable { let name: String? }
    }
}

private struct StreamResponse: Decodable {
    struct Choice: Decodable {
        let delta: FlexibleContent?
        let message: FlexibleContent?
        let finishReason: String?
        enum CodingKeys: String, CodingKey {
            case delta, message
            case finishReason = "finish_reason"
        }
    }
    let choices: [Choice]
    let usage: [String: Int]?

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        choices = (try? container.decode([Choice].self, forKey: .choices)) ?? []
        usage = try? container.decode([String: Int].self, forKey: .usage)
    }

    enum CodingKeys: String, CodingKey { case choices, usage }
}
