import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(L10n.settings).font(.system(size: 28, weight: .bold, design: .rounded))

                NavigationLink { ProvidersView() } label: { row("key.horizontal", L10n.providers, "API, OAuth, ключи и модели") }
                NavigationLink { ModelsView() } label: { row("cpu", L10n.models, "Каталог и возможности") }
                NavigationLink { RouterView() } label: { row("arrow.triangle.branch", "Маршрутизация", "Основная, резервная, код") }
                NavigationLink { TerminalView() } label: { row("terminal", L10n.terminal, "Локальные команды и удалённая среда") }
                NavigationLink { GitHubView() } label: { row("github", L10n.github, "Device Flow, репозитории, Issues") }
                NavigationLink { PluginsView() } label: { row("puzzlepiece.extension", L10n.plugins, "MCP-серверы и инструменты") }
                NavigationLink { HelpView() } label: { row("questionmark.circle", "Справка", "Как подключить модель, открыть проект и запустить агентов") }

                Panel {
                    SectionTitle(title: L10n.appearance.uppercased())
                    Picker("Тема", selection: $state.appearance) {
                        Text(L10n.system).tag(0)
                        Text(L10n.dark).tag(1)
                        Text(L10n.light).tag(2)
                    }
                    .pickerStyle(.segmented)
                    HStack {
                        Text("Язык интерфейса").font(.subheadline)
                        Spacer()
                        Text(L10n.russian).foregroundStyle(Theme.muted(scheme))
                    }
                    Toggle("Авто-подтверждение записи файлов агентом", isOn: $state.autoApproveTools)
                        .font(.subheadline)
                }

                Panel {
                    SectionTitle(title: "Безопасность")
                    Label("API-ключи и токены хранятся в Keychain", systemImage: "key.horizontal")
                    Label("Пароли аккаунтов не запрашиваются", systemImage: "checkmark.shield")
                    Label("Ограничение путей: файлы только внутри выбранного проекта", systemImage: "lock.doc")
                }
                .font(.caption)
                .foregroundStyle(Theme.muted(scheme))
            }
            .padding(16)
        }
        .scrollIndicators(.hidden)
        .nexusBackground()
        .navigationTitle(L10n.settings)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ icon: String, _ title: String, _ subtitle: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 18)).foregroundStyle(Theme.accent)
                .frame(width: 38, height: 38).background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text(scheme))
                Text(subtitle).font(.caption).foregroundStyle(Theme.muted(scheme))
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.muted(scheme))
        }
        .padding(13)
        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.border(scheme), lineWidth: 1))
    }
}
