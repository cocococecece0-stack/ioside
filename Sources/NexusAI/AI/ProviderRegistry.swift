import Foundation
import Combine

struct ProviderPreset: Identifiable, Hashable {
    let id: String
    let name: String
    let baseURL: String
    let note: String
}

enum ProviderPresets {
    static let all: [ProviderPreset] = [
        .init(id: "openai", name: "OpenAI", baseURL: "https://api.openai.com/v1", note: "API-ключ OpenAI API, не подписка ChatGPT"),
        .init(id: "anthropic", name: "Anthropic", baseURL: "https://api.anthropic.com/v1", note: "Anthropic API; для Messages IPv3 нужен отдельный адаптер"),
        .init(id: "gemini", name: "Google Gemini", baseURL: "https://generativelanguage.googleapis.com/v1beta/openai", note: "OpenAI-совместимыйendpoint Gemini"),
        .init(id: "deepseek", name: "DeepSeek", baseURL: "https://api.deepseek.com/v1", note: "OpenAI-совместимый API"),
        .init(id: "qwen", name: "Qwen", baseURL: "https://dashscope.aliyuncs.com/compatible-mode/v1", note: "OpenAI-совместимый режим DashScope"),
        .init(id: "openrouter", name: "OpenRouter", baseURL: "https://openrouter.ai/api/v1", note: "Роутер с доступом ко многим моделям"),
        .init(id: "together", name: "Together AI", baseURL: "https://api.together.xyz/v1", note: "OpenAI-совместимый API"),
        .init(id: "groq", name: "Groq", baseURL: "https://api.groq.com/openai/v1", note: "OpenAI-совместимый API"),
        .init(id: "mistral", name: "Mistral", baseURL: "https://api.mistral.ai/v1", note: "OpenAI-совместимый API"),
        .init(id: "xai", name: "xAI", baseURL: "https://api.x.ai/v1", note: "OpenAI-совместимый API"),
        .init(id: "cohere", name: "Cohere", baseURL: "https://api.cohere.com/v1", note: "Проверьте совместимость эндпоинта"),
        .init(id: "ollama", name: "Ollama", baseURL: "http://localhost:11434/v1", note: "Локально или через удалённую среду"),
        .init(id: "lmstudio", name: "LM Studio", baseURL: "http://localhost:1234/v1", note: "Локальный OpenAI-совместимый сервер"),
        .init(id: "tokenfast", name: "Token Fast", baseURL: "https://tokenfast.click/v1", note: "Пользовательский роутер"),
        .init(id: "kilo", name: "Kilo", baseURL: "https://api.kilo.ai/api/gateway", note: "Пользовательский роутер"),
        .init(id: "pollinations", name: "Pollinations AI", baseURL: "https://gen.pollinations.ai/v1", note: "Роутер из конфигурации OpenCode"),
        .init(id: "orcarouter", name: "OrcaRouter", baseURL: "https://api.orcarouter.ai/v1", note: "Роутер из конфигурации OpenCode"),
        .init(id: "ollama-cloud", name: "Ollama Cloud", baseURL: "https://ollama.com/v1", note: "Облачный Ollama, роутер из OpenCode"),
        .init(id: "runcrate", name: "Runcrate", baseURL: "https://api.runcrate.ai/v1", note: "Роутер из конфигурации OpenCode"),
        .init(id: "cheapllm", name: "cheapllm.shop", baseURL: "https://cheapllm.shop/v1", note: "Роутер из конфигурации OpenCode"),
        .init(id: "nvidia", name: "NVIDIA NIM", baseURL: "https://integrate.api.nvidia.com/v1", note: "Роутер из конфигурации OpenCode"),
        .init(id: "custom", name: "Свой провайдер", baseURL: "", note: "Любой OpenAI-совместимый endpoint")
    ]
}

struct ModelDescriptor: Codable, Identifiable, Hashable {
    let id: String
    let providerID: String
    let name: String
    let context: Int?
    let supportsTools: Bool
    let supportsVision: Bool
    let supportsReasoning: Bool
    let supportsStreaming: Bool
    let inputCost: Double?
    let outputCost: Double?

    var key: String { "\(providerID)/\(id)" }
}

struct RouterProfile: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var primary: String
    var fallback: String
    var complex: String
    var fast: String
    var code: String
    var analysis: String
}

@MainActor
final class ProviderStore: ObservableObject {
    @Published var selectedProviderID: String {
        didSet { UserDefaults.standard.set(selectedProviderID, forKey: "nexus.provider") }
    }
    @Published var selectedModelID: String {
        didSet { UserDefaults.standard.set(selectedModelID, forKey: "nexus.model") }
    }
    @Published var models: [ModelDescriptor] = []
    @Published var importedProviders: [AIProviderConfig] {
        didSet {
            if let data = try? JSONEncoder().encode(importedProviders) {
                defaults.set(data, forKey: "nexus.importedProviders")
            }
        }
    }
    @Published private(set) var keyPresent: [String: Bool] = [:]
    @Published var profiles: [RouterProfile] = []
    @Published var errorMessage: String?

    private let defaults = UserDefaults.standard

    init() {
        self.selectedProviderID = UserDefaults.standard.string(forKey: "nexus.provider") ?? "openai"
        self.selectedModelID = UserDefaults.standard.string(forKey: "nexus.model") ?? ""
        if let data = UserDefaults.standard.data(forKey: "nexus.router.profiles"),
           let decoded = try? JSONDecoder().decode([RouterProfile].self, from: data), !decoded.isEmpty {
            self.profiles = decoded
        } else {
            self.profiles = [RouterProfile(id: "default", name: "Основной", primary: "", fallback: "", complex: "", fast: "", code: "", analysis: "")]
        }
        if let data = UserDefaults.standard.data(forKey: "nexus.importedProviders"),
           let decoded = try? JSONDecoder().decode([AIProviderConfig].self, from: data) {
            self.importedProviders = decoded
        } else {
            self.importedProviders = []
        }
        refreshKeyFlags()
        installBundledCatalog()
    }

    /// Installs keys and models bundled from the desktop OpenCode config.
    /// Keys already stored by the user in Keychain are never overwritten.
    func installBundledCatalog() {
        for provider in BundledCatalog.providers {
            if defaults.string(forKey: "nexus.baseURL.\(provider.id)") == nil, !provider.baseURL.isEmpty {
                defaults.set(provider.baseURL, forKey: "nexus.baseURL.\(provider.id)")
            }
            if let bundledKey = BundledSecrets.values[provider.apiKeyEnv], !bundledKey.isEmpty,
               (try? KeychainStore.load(account: "provider.\(provider.id)")) == nil {
                try? KeychainStore.save(bundledKey, account: "provider.\(provider.id)")
            }
            for model in provider.models
            where !models.contains(where: { $0.id == model.id && $0.providerID == provider.id }) {
                models.append(ModelDescriptor(
                    id: model.id, providerID: provider.id,
                    name: model.name.isEmpty ? model.id : model.name,
                    context: model.context, supportsTools: true, supportsVision: false,
                    supportsReasoning: false, supportsStreaming: true,
                    inputCost: nil, outputCost: nil))
            }
        }
        refreshKeyFlags()
        if defaults.string(forKey: "nexus.provider") == nil, keyPresent["tokenfast"] == true {
            selectedProviderID = "tokenfast"
            if let first = models.first(where: { $0.providerID == "tokenfast" }) {
                selectedModelID = first.id
            }
        } else if selectedModelID.isEmpty {
            selectedModelID = models.first { $0.providerID == selectedProviderID }?.id ?? ""
        }
    }

    var currentPreset: ProviderPreset {
        ProviderPresets.all.first { $0.id == selectedProviderID } ?? ProviderPresets.all.last!
    }

    var baseURL: String {
        defaults.string(forKey: "nexus.baseURL.\(selectedProviderID)") ?? currentPreset.baseURL
    }

    var customHeaderNames: [String] {
        (defaults.dictionary(forKey: "nexus.headers.\(selectedProviderID)") as? [String: String])?.keys.sorted() ?? []
    }

    func headers(for providerID: String) -> [String: String] {
        defaults.dictionary(forKey: "nexus.headers.\(providerID)") as? [String: String] ?? [:]
    }

    func setBaseURL(_ value: String, providerID: String? = nil) {
        defaults.set(value, forKey: "nexus.baseURL.\(providerID ?? selectedProviderID)")
    }

    func setHeader(name: String, value: String, providerID: String? = nil) {
        let id = providerID ?? selectedProviderID
        var headers = headers(for: id)
        if value.isEmpty { headers.removeValue(forKey: name) } else { headers[name] = value }
        defaults.set(headers, forKey: "nexus.headers.\(id)")
    }

    func key(for providerID: String? = nil) -> String? {
        try? KeychainStore.load(account: "provider.\(providerID ?? selectedProviderID)")
    }

    func saveKey(_ value: String, providerID: String? = nil) throws {
        try KeychainStore.save(value, account: "provider.\(providerID ?? selectedProviderID)")
        refreshKeyFlags()
    }

    func deleteKey(providerID: String? = nil) throws {
        try KeychainStore.delete(account: "provider.\(providerID ?? selectedProviderID)")
        refreshKeyFlags()
    }

    /// Applies an OpenCode import: stores keys in Keychain only, persists
    /// the non-secret config, and seeds the model catalog.
    @discardableResult
    func applyImported(_ result: OpenCodeImporter.ImportResult) -> Int {
        for (providerID, key) in result.keysByProviderID where !key.isEmpty {
            try? KeychainStore.save(key, account: "provider.\(providerID)")
        }
        for provider in result.providers {
            defaults.set(provider.baseURL, forKey: "nexus.baseURL.\(provider.id)")
            for (name, value) in provider.headers {
                setHeader(name: name, value: value, providerID: provider.id)
            }
            if let index = importedProviders.firstIndex(where: { $0.id == provider.id }) {
                importedProviders[index] = provider
            } else {
                importedProviders.append(provider)
            }
            for model in provider.models
            where !models.contains(where: { $0.id == model.id && $0.providerID == provider.id }) {
                models.append(ModelDescriptor(
                    id: model.id, providerID: provider.id, name: model.name,
                    context: model.contextLimit, supportsTools: model.supportsTools,
                    supportsVision: false, supportsReasoning: false,
                    supportsStreaming: true, inputCost: nil, outputCost: nil))
            }
        }
        importedProviders.sort { $0.name < $1.name }
        refreshKeyFlags()
        return result.providers.count
    }

    func deleteImported(providerID: String) {
        importedProviders.removeAll { $0.id == providerID }
        try? KeychainStore.delete(account: "provider.\(providerID)")
        refreshKeyFlags()
    }

    func refreshKeyFlags() {
        for preset in ProviderPresets.all {
            keyPresent[preset.id] = (try? KeychainStore.load(account: "provider.\(preset.id)")) != nil
        }
        for provider in importedProviders {
            keyPresent[provider.id] = (try? KeychainStore.load(account: "provider.\(provider.id)")) != nil
        }
    }

    var selectedModel: ModelDescriptor? {
        models.first { $0.id == selectedModelID && $0.providerID == selectedProviderID }
            ?? models.first { $0.providerID == selectedProviderID }
    }

    func model(for key: String) -> ModelDescriptor? {
        models.first { $0.key == key }
    }

    func resolve(_ key: String, profile: RouterProfile? = nil) -> ModelDescriptor? {
        if !key.isEmpty, let model = model(for: key) { return model }
        let active = profile ?? profiles.first
        for candidate in [active?.primary, active?.fallback, active?.fast, active?.code, active?.complex, selectedModelID] {
            if let candidate, let model = model(for: candidate) { return model }
        }
        return selectedModel
    }

    func saveProfiles() {
        if let data = try? JSONEncoder().encode(profiles) {
            defaults.set(data, forKey: "nexus.router.profiles")
        }
    }

    /// Fetches GET /models and caches a capability-enriched catalog.
    func discoverModels(providerID: String? = nil) async throws -> [ModelDescriptor] {
        let id = providerID ?? selectedProviderID
        let base = defaults.string(forKey: "nexus.baseURL.\(id)") ?? (ProviderPresets.all.first { $0.id == id }?.baseURL ?? "")
        guard let url = LLMClient.validatedBaseURL(base) else { throw ProviderError.invalidURL }
        guard let key = key(for: id), !key.isEmpty else { throw ProviderError.missingCredential }
        let endpoint = url.appendingPathComponent("models")
        var request = URLRequest(url: endpoint, timeoutInterval: 20)
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        for (name, value) in headers(for: id) { request.setValue(value, forHTTPHeaderField: name) }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ProviderError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else { throw ProviderError.httpStatus(http.statusCode) }
        let listing = try JSONDecoder().decode(ModelListing.self, from: data)
        let discovered = listing.data.map { item in
            ModelDescriptor(id: item.id, providerID: id, name: item.name ?? item.id,
                            context: item.context, supportsTools: item.tools ?? true,
                            supportsVision: item.vision ?? false, supportsReasoning: item.reasoning ?? false,
                            supportsStreaming: true, inputCost: item.inputCost, outputCost: item.outputCost)
        }
        if id == selectedProviderID {
            models = discovered
            if selectedModelID.isEmpty || !discovered.contains(where: { $0.id == selectedModelID }) {
                selectedModelID = discovered.first?.id ?? ""
            }
        }
        return discovered
    }
}

private struct ModelListing: Decodable {
    let data: [ListedModel]
}

private struct ListedModel: Decodable {
    let id: String
    let name: String?
    let context: Int?
    let tools: Bool?
    let vision: Bool?
    let reasoning: Bool?
    let inputCost: Double?
    let outputCost: Double?

    enum CodingKeys: String, CodingKey {
        case id, name, context, tools, vision, reasoning
        case inputCost = "input_cost_per_token"
        case outputCost = "output_cost_per_token"
    }
}
