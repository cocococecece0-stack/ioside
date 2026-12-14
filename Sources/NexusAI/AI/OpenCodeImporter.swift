import Foundation

enum ProviderKind: String, Codable, CaseIterable, Identifiable {
    case openaiCompatible = "openai-compatible"
    case anthropic
    case gemini
    case ollama

    var id: String { rawValue }
    var title: String {
        switch self {
        case .openaiCompatible: return "OpenAI-совместимый / Роутер"
        case .anthropic: return "Anthropic"
        case .gemini: return "Gemini"
        case .ollama: return "Ollama / Local"
        }
    }
}

struct AIModelItem: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    var contextLimit: Int?
    var supportsTools: Bool

    init(id: String, name: String, contextLimit: Int? = nil, supportsTools: Bool = true) {
        self.id = id
        self.name = name
        self.contextLimit = contextLimit
        self.supportsTools = supportsTools
    }
}

struct AIProviderConfig: Codable, Identifiable, Hashable {
    let id: String
    var name: String
    var kind: ProviderKind
    var baseURL: String
    var headers: [String: String]
    var models: [AIModelItem]
    var selectedModelID: String?
    var isEnabled: Bool
    var importedFromOpenCode: Bool
}

enum OpenCodeImporter {
    struct ImportResult {
        let providers: [AIProviderConfig]
        let keysByProviderID: [String: String]
    }

    enum ImportError: LocalizedError {
        case invalidJSON
        var errorDescription: String? { "Некорректный JSON/JSONC конфиг OpenCode" }
    }

    /// Imports providers, routers, models and API keys from an OpenCode
    /// JSON/JSONC config text. Values like `{env:FOO}` are NOT treated as
    /// keys — they are placeholders, the real secret must be pasted by hand.
    static func importFromJSONText(_ rawText: String) throws -> ImportResult {
        let sanitized = stripJSONCommentsAndTrailingCommas(rawText)
        guard let data = sanitized.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data),
              let object = root as? [String: Any] else {
            throw ImportError.invalidJSON
        }

        let providersMap: [String: Any]
        if let p = object["provider"] as? [String: Any] {
            providersMap = p
        } else if let p = object["providers"] as? [String: Any] {
            providersMap = p
        } else {
            providersMap = object
        }

        var providers: [AIProviderConfig] = []
        var keys: [String: String] = [:]

        for (rawKey, rawValue) in providersMap {
            guard let dict = rawValue as? [String: Any] else { continue }
            let options = dict["options"] as? [String: Any] ?? dict["settings"] as? [String: Any] ?? [:]

            let baseURL = ((dict["baseUrl"] as? String)
                ?? (dict["base_url"] as? String)
                ?? (options["baseURL"] as? String)
                ?? (options["baseUrl"] as? String)
                ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "/"))

            guard !baseURL.isEmpty else { continue }

            let cleanID = makeSafeID(from: rawKey)
            guard !cleanID.isEmpty else { continue }
            let displayName = (dict["name"] as? String) ?? rawKey

            var headers: [String: String] = [:]
            if let rawHeaders = (dict["headers"] as? [String: Any]) ?? (options["headers"] as? [String: Any]) {
                for (hKey, hVal) in rawHeaders { headers[hKey] = "\(hVal)" }
            }

            if let apiKey = (dict["apiKey"] as? String)
                ?? (dict["api_key"] as? String)
                ?? (options["apiKey"] as? String)
                ?? (options["api_key"] as? String) {
                let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty, !trimmed.hasPrefix("{env:") {
                    keys[cleanID] = trimmed
                }
            }

            let models = parseModels(from: dict["models"])
            let hint = "\((dict["protocol"] as? String) ?? "") \((dict["npm"] as? String) ?? (dict["package"] as? String) ?? "")"
            let kind = detectKind(baseURL: baseURL, hint: hint)

            providers.append(AIProviderConfig(
                id: cleanID,
                name: displayName,
                kind: kind,
                baseURL: baseURL,
                headers: headers,
                models: models,
                selectedModelID: models.first?.id,
                isEnabled: true,
                importedFromOpenCode: true
            ))
        }

        return ImportResult(providers: providers.sorted { $0.name < $1.name }, keysByProviderID: keys)
    }

    private static func parseModels(from rawModels: Any?) -> [AIModelItem] {
        if let array = rawModels as? [Any] {
            return array.compactMap { item -> AIModelItem? in
                if let str = item as? String {
                    return AIModelItem(id: str, name: str)
                }
                if let dict = item as? [String: Any] {
                    let id = (dict["id"] as? String) ?? (dict["name"] as? String) ?? ""
                    guard !id.isEmpty else { return nil }
                    let name = (dict["name"] as? String) ?? id
                    let limit = (dict["contextWindow"] as? Int)
                        ?? ((dict["limit"] as? [String: Any])?["context"] as? Int)
                    let tools = (dict["supportsTools"] as? Bool) ?? (dict["tool_call"] as? Bool) ?? true
                    return AIModelItem(id: id, name: name, contextLimit: limit, supportsTools: tools)
                }
                return nil
            }
        }
        if let dict = rawModels as? [String: Any] {
            return dict.compactMap { modelKey, val -> AIModelItem? in
                if let mDict = val as? [String: Any] {
                    let id = (mDict["id"] as? String) ?? modelKey
                    let name = (mDict["name"] as? String) ?? modelKey
                    let limit = (mDict["contextWindow"] as? Int)
                        ?? ((mDict["limit"] as? [String: Any])?["context"] as? Int)
                        ?? ((mDict["capabilities"] as? [String: Any])?["context"] as? Int)
                    let tools = (mDict["supportsTools"] as? Bool)
                        ?? (((mDict["capabilities"] as? [String: Any])?["tools"] as? Bool) ?? true)
                    return AIModelItem(id: id, name: name, contextLimit: limit, supportsTools: tools)
                }
                return AIModelItem(id: modelKey, name: modelKey)
            }
        }
        return []
    }

    private static func detectKind(baseURL: String, hint: String) -> ProviderKind {
        let joined = "\(baseURL) \(hint)".lowercased()
        if joined.contains("anthropic") { return .anthropic }
        if joined.contains("generativelanguage") || joined.contains("gemini") { return .gemini }
        if joined.contains("11434") || joined.contains("ollama") { return .ollama }
        return .openaiCompatible
    }

    private static func makeSafeID(from input: String) -> String {
        let lowered = input.lowercased()
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let mapped = lowered.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" }
        let collapsed = String(mapped).replacingOccurrences(of: "--+", with: "-", options: .regularExpression)
        return collapsed.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    }

    private static func stripJSONCommentsAndTrailingCommas(_ text: String) -> String {
        let noLineComments = text.replacingOccurrences(
            of: #"(?m)^\s*//.*$"#,
            with: "",
            options: .regularExpression
        )
        return noLineComments.replacingOccurrences(
            of: #",\s*([}\]])"#,
            with: "$1",
            options: .regularExpression
        )
    }
}
