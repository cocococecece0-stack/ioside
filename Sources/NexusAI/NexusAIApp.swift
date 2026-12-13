import SwiftUI

@main
struct NexusAIApp: App {
    @StateObject private var workspace = WorkspaceStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(workspace)
                .preferredColorScheme(.dark)
        }
    }
}
