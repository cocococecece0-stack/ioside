import Foundation
import Combine
import SwiftUI

@MainActor
final class AppState: ObservableObject {
    let workspace = WorkspaceStore()
    let provider = ProviderStore()
    lazy var agent: AgentEngine = AgentEngine(workspace: workspace, provider: provider)
    lazy var cli: MultiEngineCLIRunner = MultiEngineCLIRunner(projectRootProvider: { [weak self] in
        self?.workspace.projectURL
    })

    @Published var appearance: Int {
        didSet { UserDefaults.standard.set(appearance, forKey: "nexus.appearance") }
    }
    @Published var autoApproveTools: Bool {
        didSet { UserDefaults.standard.set(autoApproveTools, forKey: "nexus.autoApprove") }
    }
    @Published var remoteURL: String {
        didSet { UserDefaults.standard.set(remoteURL, forKey: "nexus.remoteURL") }
    }
    @Published var githubClientID: String {
        didSet { UserDefaults.standard.set(githubClientID, forKey: "nexus.githubClientID") }
    }
    @Published var mcpServers: [MCPServerConfig] {
        didSet {
            let sanitized = mcpServers.map { MCPServerConfig(id: $0.id, name: $0.name, url: $0.url, token: nil) }
            if let data = try? JSONEncoder().encode(sanitized) {
                UserDefaults.standard.set(data, forKey: "nexus.mcpServers")
            }
        }
    }

    private var cancellables = Set<AnyCancellable>()

    init() {
        self.appearance = UserDefaults.standard.object(forKey: "nexus.appearance") as? Int ?? 0
        self.autoApproveTools = UserDefaults.standard.bool(forKey: "nexus.autoApprove")
        self.remoteURL = UserDefaults.standard.string(forKey: "nexus.remoteURL") ?? ""
        self.githubClientID = UserDefaults.standard.string(forKey: "nexus.githubClientID") ?? ""
        if let data = UserDefaults.standard.data(forKey: "nexus.mcpServers"),
           let servers = try? JSONDecoder().decode([MCPServerConfig].self, from: data) {
            self.mcpServers = servers
        } else {
            self.mcpServers = []
        }
        workspace.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &cancellables)
        provider.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &cancellables)
        agent.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &cancellables)
        cli.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &cancellables)
    }

    var colorScheme: ColorScheme? {
        appearance == 1 ? .dark : appearance == 2 ? .light : nil
    }
}
