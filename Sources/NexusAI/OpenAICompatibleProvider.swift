import Foundation

struct ProviderMessage: Encodable, Sendable {
    let role: String
    let content: String
}

struct OpenAICompatibleProvider: Sendable {
    let baseURL: String
    let apiKey: String

    func availableModelCount() async throws -> Int {
        guard let base = Self.validatedBaseURL(baseURL) else {
            throw ProviderError.invalidURL
        }
        let endpoint = base.appendingPathComponent("models")
        var request = URLRequest(url: endpoint, timeoutInterval: 20)
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw ProviderError.invalidResponse }
        guard (200..<300).contains(response.statusCode) else { throw ProviderError.httpStatus(response.statusCode) }
        let listing = try JSONDecoder().decode(ModelListing.self, from: data)
        return listing.data.count
    }

    func streamChat(model: String, messages: [ProviderMessage], onDelta: @escaping @Sendable @MainActor (String) -> Void) async throws {
        guard let base = Self.validatedBaseURL(baseURL) else {
            throw ProviderError.invalidURL
        }
        let endpoint = base.appendingPathComponent("chat/completions")
        var request = URLRequest(url: endpoint, timeoutInterval: 120)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(ChatRequest(model: model, messages: messages))
        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let response = response as? HTTPURLResponse else { throw ProviderError.invalidResponse }
        guard (200..<300).contains(response.statusCode) else { throw ProviderError.httpStatus(response.statusCode) }

        var receivedText = false
        for try await line in bytes.lines {
            guard line.hasPrefix("data:") else { continue }
            let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
            if payload == "[DONE]" { break }
            guard let data = payload.data(using: .utf8), let event = try? JSONDecoder().decode(StreamEvent.self, from: data),
                  let delta = event.choices.first?.delta.content, !delta.isEmpty else { continue }
            receivedText = true
            await onDelta(delta)
        }
        guard receivedText else { throw ProviderError.emptyResponse }
    }

    static func validatedBaseURL(_ value: String) -> URL? {
        guard let url = URL(string: value), let scheme = url.scheme?.lowercased(), let host = url.host?.lowercased(),
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil else { return nil }
        if scheme == "https" { return url }
        if scheme == "http", ["localhost", "127.0.0.1", "::1"].contains(host) { return url }
        return nil
    }
}

private struct ChatRequest: Encodable {
    let model: String
    let messages: [ProviderMessage]
    let stream = true
}

private struct StreamEvent: Decodable {
    struct Choice: Decodable {
        struct Delta: Decodable { let content: String? }
        let delta: Delta
    }
    let choices: [Choice]
}

private struct ModelListing: Decodable {
    let data: [ListedModel]
}

private struct ListedModel: Decodable {
    let id: String
}

enum ProviderError: LocalizedError {
    case invalidURL, invalidResponse, httpStatus(Int), emptyResponse, missingCredential, streamMessage(String)
    var errorDescription: String? {
        switch self {
        case .invalidURL: "Enter a valid HTTPS API base URL (HTTP is allowed for localhost only)."
        case .invalidResponse: "The provider returned an invalid HTTP response."
        case .httpStatus(let status): "The provider returned HTTP \(status). Check the endpoint and API credential."
        case .emptyResponse: "Провайдер прислал пустой ответ (нет ни текста, ни reasoning). Проверьте выбранную модель и роутер."
        case .streamMessage(let message): "Провайдер вернул ошибку: \(message)"
        case .missingCredential: "Enter and save an API key before connecting."
        }
    }
}
