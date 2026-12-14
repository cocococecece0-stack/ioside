import Foundation

/// Routers and models exported from the desktop OpenCode configuration.
/// This file contains NO secrets: keys are referenced by environment-variable
/// name and injected into `BundledSecrets` by GitHub Actions from repository
/// Secrets at build time.
struct BundledProviderModel: Codable, Hashable {
    let id: String
    let name: String
    let context: Int?
    let output: Int?
}

struct BundledProvider: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let npm: String
    let baseURL: String
    let apiKeyEnv: String
    let apiKey: String
    let models: [BundledProviderModel]
}

enum BundledCatalog {
    static let providers: [BundledProvider] = {
        guard let url = Bundle.main.url(forResource: "bundled-providers", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([BundledProvider].self, from: data) else {
            return []
        }
        return decoded
    }()

    static var modelCount: Int {
        providers.reduce(0) { $0 + $1.models.count }
    }

    static var providersWithBundledKey: Int {
        providers.filter { !(BundledSecrets.values[$0.apiKeyEnv] ?? "").isEmpty }.count
    }
}
