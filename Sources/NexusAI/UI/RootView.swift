import SwiftUI

struct RootView: View {
    @EnvironmentObject private var state: AppState
    @State private var tab = 0

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { HomeView() }
                .tag(0)
                .tabItem { tabLabel(L10n.home, systemImage: "square.grid.2x2.fill") }

            NavigationStack { WorkspaceView() }
                .tag(1)
                .tabItem { tabLabel(L10n.projects, systemImage: "folder.fill") }

            NavigationStack { ChatView() }
                .tag(2)
                .tabItem { tabLabel(L10n.chat, systemImage: "bubble.left.and.bubble.right.fill") }

            NavigationStack { AgentsView() }
                .tag(3)
                .tabItem { tabLabel(L10n.agents, systemImage: "cpu") }

            NavigationStack { MoreView(tab: $tab) }
                .tag(4)
                .tabItem { tabLabel(L10n.more, systemImage: "ellipsis.circle.fill") }
        }
        .tint(Theme.accent)
    }

    /// Compact tab item: fixed small fonts so Russian labels never truncate.
    private func tabLabel(_ title: String, systemImage: String) -> some View {
        VStack(spacing: 1) {
            Image(systemName: systemImage)
                .font(.system(size: 19, weight: .regular))
            Text(title)
                .font(.system(size: 10, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.68)
        }
    }
}

// MARK: - Home

struct HomeView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                hero
                projectCard
                quickActions
                statusPanel
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .nexusBackground()
        .navigationTitle(L10n.appName)
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { SettingsView() } label: {
                    Image(systemName: "gearshape.fill").foregroundStyle(Theme.accent)
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(Theme.accent.gradient)
                Image(systemName: "chevron.left.forwardslash.chevron.right")
                    .font(.system(size: 15, weight: .bold, design: .monospaced)).foregroundStyle(.white)
            }
            .frame(width: 38, height: 38)
            VStack(alignment: .leading, spacing: 1) {
                Text("IIde").font(.system(size: 16, weight: .heavy, design: .rounded)).tracking(1.0)
                Text("МОБИЛЬНАЯ AI IDE").font(.system(size: 9, weight: .semibold, design: .rounded))
                    .tracking(0.9).foregroundStyle(Theme.muted(scheme))
            }
            Spacer()
            StatusDot(active: state.provider.key() != nil)
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(state.workspace.projectURL == nil ? "Среда разработки\nв вашем iPhone." : "С возвращением.")
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .tracking(-0.7).fixedSize(horizontal: false, vertical: true)
            Text(state.workspace.projectURL == nil
                 ? "Откройте проект, подключите модель и поручите агенту реальную задачу."
                 : "Проект готов. Продолжайте работу или запустите агентов.")
                .font(.subheadline).foregroundStyle(Theme.muted(scheme))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }

    private var projectCard: some View {
        Panel {
            HStack {
                Label("РАБОЧАЯ ПАПКА", systemImage: "square.stack.3d.up.fill")
                    .font(.system(size: 11, weight: .bold, design: .rounded)).tracking(0.8)
                    .foregroundStyle(Theme.accent)
                Spacer()
                StatusDot(active: state.workspace.projectURL != nil)
            }
            if let project = state.workspace.projectURL {
                HStack(spacing: 12) {
                    Image(systemName: "folder.fill").font(.system(size: 20)).foregroundStyle(Theme.accent)
                        .frame(width: 46, height: 46).background(Theme.accent.opacity(0.13), in: RoundedRectangle(cornerRadius: 13))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(project.lastPathComponent).font(.headline).lineLimit(1).truncationMode(.middle)
                        Text("\(state.workspace.files.count) файлов · локальная копия" + (state.workspace.sourceFolderName.map { " · оригинал: \($0)" } ?? ""))
                            .font(.caption).foregroundStyle(Theme.muted(scheme))
                    }
                    Spacer(minLength: 0)
                    NavigationLink { WorkspaceView() } label: {
                        Image(systemName: "arrow.up.right").font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 36, height: 36).background(Theme.accent, in: Circle())
                    }
                }
                .padding(.top, 4)
            } else {
                Text("Выберите папку в «Файлы». IIde создаст приватную рабочую копию на устройстве.")
                    .font(.subheadline).foregroundStyle(Theme.muted(scheme))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
                NavigationLink { WorkspaceView() } label: {
                    HStack {
                        Image(systemName: "folder.badge.plus")
                        Text("Выбрать проект").fontWeight(.semibold)
                        Spacer()
                        Image(systemName: "arrow.right").font(.caption.weight(.bold))
                    }
                    .foregroundStyle(.white).padding(.horizontal, 14).frame(height: 46)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 13))
                }
                .padding(.top, 2)
            }
        }
    }

    private var quickActions: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "Быстрый доступ")
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                NavigationLink { ChatView() } label: {
                    quickCard("Опросить модель", "sparkles", Theme.accent)
                }
                NavigationLink { AgentsView() } label: {
                    quickCard("Запустить агентов", "cpu", Theme.accent2)
                }
                NavigationLink { WorkspaceView() } label: {
                    quickCard("Открыть код", "chevron.left.forwardslash.chevron.right", .orange)
                }
                NavigationLink { MoreView(tab: .constant(4)) } label: {
                    quickCard("Интеграции", "point.3.connected.trianglepath.dotted", Theme.green)
                }
            }
        }
    }

    private var statusPanel: some View {
        Panel {
            SectionTitle(title: "Состояние")
            HStack(spacing: 12) {
                statusItem("Провайдер", state.provider.selectedProviderID, state.provider.key() != nil)
                statusItem("Модель", state.provider.selectedModelID.isEmpty ? "не выбрана" : state.provider.selectedModelID, !state.provider.selectedModelID.isEmpty)
                statusItem("Среда", state.remoteURL.isEmpty ? "Локально на iPhone" : "Сервер подключён", !state.remoteURL.isEmpty)
            }
        }
    }

    private func statusItem(_ title: String, _ value: String, _ active: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) { StatusDot(active: active); Text(title).font(.caption2).foregroundStyle(Theme.muted(scheme)) }
            Text(value).font(.caption.weight(.semibold)).lineLimit(1).truncationMode(.middle)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func quickCard(_ title: String, _ icon: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon).font(.system(size: 17, weight: .semibold)).foregroundStyle(color)
                .frame(width: 36, height: 36).background(color.opacity(0.13), in: RoundedRectangle(cornerRadius: 11))
            Text(title).font(.subheadline.weight(.semibold)).lineLimit(2)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 104, alignment: .leading)
        .padding(13)
        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.border(scheme), lineWidth: 1))
    }

}

// MARK: - More

struct MoreView: View {
    @Binding var tab: Int
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var scheme

    private let items: [(String, String, String)] = [
        (L10n.models, "cpu", "model"),
        (L10n.providers, "key.horizontal", "provider"),
        (L10n.terminal, "terminal", "terminal"),
        (L10n.github, "github", "github"),
        (L10n.plugins, "puzzlepiece.extension", "plugin"),
        (L10n.settings, "gearshape", "settings")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Разделы").font(.system(size: 28, weight: .bold, design: .rounded))
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    ForEach(items, id: \.2) { item in
                        NavigationLink { destination(item.2) } label: {
                            VStack(alignment: .leading, spacing: 12) {
                                Image(systemName: item.1).font(.system(size: 21, weight: .semibold)).foregroundStyle(Theme.accent)
                                    .frame(width: 44, height: 44).background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 13))
                                Text(item.0).font(.subheadline.weight(.semibold))
                                Spacer(minLength: 0)
                            }
                            .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
                            .padding(14)
                            .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 17))
                            .overlay(RoundedRectangle(cornerRadius: 17).stroke(Theme.border(scheme), lineWidth: 1))
                        }
                    }
                }
            }
            .padding(16)
        }
        .scrollIndicators(.hidden)
        .nexusBackground()
        .navigationTitle(L10n.more)
    }

    @ViewBuilder
    private func destination(_ key: String) -> some View {
        switch key {
        case "model": ModelsView()
        case "provider": ProvidersView()
        case "terminal": TerminalView()
        case "github": GitHubView()
        case "plugin": PluginsView()
        default: SettingsView()
        }
    }

}
