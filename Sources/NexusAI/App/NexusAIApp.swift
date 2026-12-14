import SwiftUI

@main
struct NexusAIApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .background(Color(uiColor: .systemBackground).ignoresSafeArea())
                .environmentObject(state)
                .preferredColorScheme(state.colorScheme)
        }
    }
}
