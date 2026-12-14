import SwiftUI

// MARK: - Terminal

struct TerminalView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var scheme
    @State private var command = ""
    @State private var lines: [String] = ["NEXUS Terminal. Введите help для списка локальных команд."]
    @State private var history: [String] = []
    @State private var historyIndex = 0
    @State private var mode = 0
    @State private var remoteToken = ""

    var body: some View {
        VStack(spacing: 0) {
            Picker("Режим", selection: $mode) {
                Text(L10n.localCommands).tag(0)
                Text(L10n.remoteRuntime).tag(1)
            }
            .pickerStyle(.segmented)
            .padding(12)
            .background(Theme.surface(scheme))

            if mode == 1 {
                VStack(alignment: .leading, spacing: 6) {
                    TextField("https://runtime.example.com", text: $state.remoteURL)
                        .textInputAutocapitalization(.never).keyboardType(.URL)
                    SecureField("Токен удалённой среды", text: $remoteToken)
                    Text("Выполнение идёт на внешней машине. Команды и вывод не являются доверенными данными.")
                        .font(.caption2).foregroundStyle(Theme.muted(scheme))
                }
                .padding(12)
                .background(Theme.surface2(scheme))
            }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(lines.indices, id: \.self) { index in
                        Text(lines[index])
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(Theme.text(scheme))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                }
                .padding(12)
            }
            .background(Theme.background(scheme))

            HStack(spacing: 8) {
                TextField("Команда", text: $command)
                    .autocapitalization(.none).autocorrectionDisabled()
                    .onSubmit { run() }
                    .textInputAutocapitalization(.never)
                Button(L10n.run) { run() }
                    .buttonStyle(.borderedProminent).tint(Theme.accent)
            }
            .padding(12)
            .background(Theme.surface(scheme))
        }
        .nexusBackground()
        .navigationTitle(L10n.terminal)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button { lines.removeAll() } label: { Image(systemName: "trash") }
        }
        .onAppear { remoteToken = (try? KeychainStore.load(account: "remote-runtime")) ?? "" }
    }

    private func run() {
        let text = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        command = ""
        history.append(text)
        historyIndex = history.count
        lines.append("❯ \(text)")
        if mode == 0 {
            lines.append(LocalCommandRunner.run(text, workspace: state.workspace, provider: state.provider))
        } else {
            lines.append("Выполнение…")
            Task {
                do {
                    if !remoteToken.isEmpty { try KeychainStore.save(remoteToken, account: "remote-runtime") }
                    let runtime = RemoteRuntime(baseURL: state.remoteURL,
                                                token: (try? KeychainStore.load(account: "remote-runtime")) ?? "")
                    let result = try await runtime.execute(text)
                    lines.removeLast()
                    lines.append(result.output)
                    lines.append("[exit \(result.exitCode)]")
                } catch {
                    lines.removeLast()
                    lines.append("Ошибка: \(error.localizedDescription)")
                }
            }
        }
    }
}

// MARK: - GitHub

struct GitHubView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var scheme
    @State private var deviceCode: GitHubDeviceCode?
    @State private var repos: [GitHubRepo] = []
    @State private var issues: [GitHubIssue] = []
    @State private var selectedRepo = ""
    @State private var issueTitle = ""
    @State private var message = ""
    @State private var polling = false

    private var token: String? { try? KeychainStore.load(account: "github") }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("GitHub").font(.system(size: 28, weight: .bold, design: .rounded))
                Panel {
                    SectionTitle(title: "АВТОРИЗАЦИЯ")
                    TextField("OAuth Client ID", text: $state.githubClientID)
                        .textInputAutocapitalization(.never)
                    Text("Используется официальный Device Flow. Пароль аккаунта не запрашивается.")
                        .font(.caption2).foregroundStyle(Theme.muted(scheme))
                    if token == nil {
                        PrimaryButton(title: L10n.githubConnect, icon: "github", busy: polling) {
                            Task { await startLogin() }
                        }
                        if let deviceCode {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Код: \(deviceCode.userCode)")
                                    .font(.system(size: 20, weight: .bold, design: .monospaced))
                                Text("Откройте \(deviceCode.verificationUri) и подтвердите код.")
                                    .font(.caption).foregroundStyle(Theme.muted(scheme))
                                Button("Открыть страницу") {
                                    if let url = URL(string: deviceCode.verificationUri) { UIApplication.shared.open(url) }
                                }
                            }
                            .padding(.top, 4)
                        }
                    } else {
                        Label(L10n.githubConnected, systemImage: "checkmark.shield.fill").foregroundStyle(Theme.green)
                        Button("Отозвать доступ") {
                            try? KeychainStore.delete(account: "github")
                            repos.removeAll(); issues.removeAll(); message = "Токен удалён."
                        }
                        .font(.caption).foregroundStyle(Theme.red)
                    }
                    if !message.isEmpty { Text(message).font(.caption).foregroundStyle(Theme.muted(scheme)) }
                }

                if token != nil {
                    Panel {
                        SectionTitle(title: L10n.repositories)
                        Button { Task { await loadRepos() } } label: { Label("Загрузить", systemImage: "arrow.triangle.2.circlepath") }
                        ForEach(repos) { repo in
                            Button {
                                selectedRepo = repo.fullName
                                Task { await loadIssues() }
                            } label: {
                                HStack {
                                    Image(systemName: repo.privateRepo ? "lock" : "book").foregroundStyle(Theme.accent)
                                    VStack(alignment: .leading) {
                                        Text(repo.fullName).font(.caption.weight(.semibold)).lineLimit(1)
                                    }
                                    Spacer()
                                    if selectedRepo == repo.fullName { Image(systemName: "checkmark") }
                                }
                            }
                            .buttonStyle(.plain).padding(.vertical, 5)
                        }
                    }
                    Panel {
                        SectionTitle(title: L10n.issues)
                        TextField("Репозиторий (owner/name)", text: $selectedRepo)
                            .textInputAutocapitalization(.never).font(.caption)
                        TextField("Заголовок Issue", text: $issueTitle).font(.caption)
                        Button(L10n.createIssue) { Task { await createIssue() } }
                            .disabled(selectedRepo.isEmpty || issueTitle.isEmpty)
                        ForEach(issues) { issue in
                            HStack {
                                Text("#\(issue.number) \(issue.title)").font(.caption).lineLimit(1)
                                Spacer()
                                Text(issue.state).font(.caption2).foregroundStyle(Theme.muted(scheme))
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
        .scrollIndicators(.hidden)
        .nexusBackground()
        .navigationTitle(L10n.github)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func startLogin() async {
        polling = true
        defer { polling = false }
        let client = GitHubClient(clientID: state.githubClientID, token: nil)
        do {
            let code = try await client.requestDeviceCode()
            deviceCode = code
            message = "Ожидаем подтверждения…"
            let interval = max(5, code.interval ?? 5)
            let deadline = Date().addingTimeInterval(Double(code.expiresIn ?? 600))
            while Date() < deadline {
                try await Task.sleep(for: .seconds(interval))
                do {
                    let access = try await client.exchangeDeviceCode(code.deviceCode)
                    try KeychainStore.save(access, account: "github")
                    message = "GitHub подключён."
                    deviceCode = nil
                    await loadRepos()
                    return
                } catch GitHubError.pending { continue }
            }
            message = "Время подтверждения истекло."
        } catch { message = error.localizedDescription }
    }

    private func loadRepos() async {
        guard let token else { return }
        do { repos = try await GitHubClient(clientID: state.githubClientID, token: token).repositories() }
        catch { message = error.localizedDescription }
    }

    private func loadIssues() async {
        guard let token, !selectedRepo.isEmpty else { return }
        do { issues = try await GitHubClient(clientID: state.githubClientID, token: token).issues(repo: selectedRepo) }
        catch { message = error.localizedDescription }
    }

    private func createIssue() async {
        guard let token, !selectedRepo.isEmpty else { return }
        do {
            let issue = try await GitHubClient(clientID: state.githubClientID, token: token)
                .createIssue(repo: selectedRepo, title: issueTitle, body: "Создано из NEXUS AI")
            issues.insert(issue, at: 0)
            issueTitle = ""
            message = "Issue #\(issue.number) создан."
        } catch { message = error.localizedDescription }
    }
}

// MARK: - Plugins / MCP

struct PluginsView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var scheme
    @State private var showAdd = false
    @State private var serverName = ""
    @State private var serverURL = ""
    @State private var serverToken = ""
    @State private var tools: [MCPTool] = []
    @State private var selectedTool: MCPTool?
    @State private var arguments = "{}"
    @State private var result = ""
    @State private var message = ""
    @State private var activeServerID: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Плагины и MCP").font(.system(size: 28, weight: .bold, design: .rounded))
                Text("MCP-серверы работают внешними процессами. Приложение использует только разрешённые инструменты.")
                    .font(.subheadline).foregroundStyle(Theme.muted(scheme))
                Panel {
                    SectionTitle(title: L10n.mcpservers, action: { showAdd = true }, actionTitle: "Добавить")
                    if state.mcpServers.isEmpty { Text("Серверов пока нет.").font(.caption).foregroundStyle(Theme.muted(scheme)) }
                    ForEach(state.mcpServers) { server in
                        HStack {
                            Image(systemName: "puzzlepiece.extension").foregroundStyle(Theme.accent)
                            VStack(alignment: .leading) {
                                Text(server.name).font(.caption.weight(.semibold))
                                Text(server.url).font(.caption2).foregroundStyle(Theme.muted(scheme)).lineLimit(1)
                            }
                            Spacer()
                            Button { Task { await loadTools(from: server) } } label: { Image(systemName: "arrow.triangle.2.circlepath") }
                            Button(role: .destructive) {
                                try? KeychainStore.delete(account: "mcp.\(server.id)")
                                state.mcpServers.removeAll { $0.id == server.id }
                            } label: { Image(systemName: "trash") }
                        }
                        .buttonStyle(.plain)
                    }
                }
                if !tools.isEmpty {
                    Panel {
                        SectionTitle(title: "Инструменты сервера")
                        ForEach(tools) { tool in
                            Button { selectedTool = tool } label: {
                                VStack(alignment: .leading) {
                                    Text(tool.name).font(.caption.monospaced()).foregroundStyle(Theme.text(scheme))
                                    if let d = tool.description { Text(d).font(.caption2).foregroundStyle(Theme.muted(scheme)).lineLimit(2) }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                if let tool = selectedTool {
                    Panel {
                        Text("Вызов: \(tool.name)").font(.subheadline.weight(.semibold))
                        TextEditor(text: $arguments)
                            .font(.system(size: 12, design: .monospaced)).frame(height: 90)
                            .scrollContentBackground(.hidden)
                            .background(Theme.surface2(scheme), in: RoundedRectangle(cornerRadius: 8))
                        Button(L10n.callTool) { Task { await call(tool) } }
                        if !result.isEmpty {
                            Text(result).font(.caption).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                if !message.isEmpty { Text(message).font(.caption).foregroundStyle(Theme.muted(scheme)) }
            }
            .padding(16)
        }
        .scrollIndicators(.hidden)
        .nexusBackground()
        .navigationTitle(L10n.plugins)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showAdd) {
            NavigationStack {
                Form {
                    TextField("Название", text: $serverName)
                    TextField("URL (http/https)", text: $serverURL).textInputAutocapitalization(.never)
                    SecureField("Токен (необязательно)", text: $serverToken)
                    Button(L10n.create) {
                        guard let url = URL(string: serverURL), ["http", "https"].contains(url.scheme ?? "") else {
                            message = "Некорректный URL."
                            return
                        }
                        let id = UUID().uuidString
                        if !serverToken.isEmpty { try? KeychainStore.save(serverToken, account: "mcp.\(id)") }
                        state.mcpServers.append(MCPServerConfig(id: id, name: serverName, url: serverURL, token: nil))
                        showAdd = false
                        serverName = ""; serverURL = ""; serverToken = ""
                    }
                }
                .navigationTitle(L10n.addMCP)
                .toolbar { Button(L10n.cancel) { showAdd = false } }
            }
            .presentationDetents([.medium])
        }
    }

    private func loadTools(from server: MCPServerConfig) async {
        activeServerID = server.id
        var resolved = server
        resolved.token = try? KeychainStore.load(account: "mcp.\(server.id)")
        do { tools = try await MCPClient(server: resolved).tools(); message = "Найдено инструментов: \(tools.count)" }
        catch { message = error.localizedDescription }
    }

    private func call(_ tool: MCPTool) async {
        guard let id = activeServerID, var server = state.mcpServers.first(where: { $0.id == id }) else { return }
        server.token = try? KeychainStore.load(account: "mcp.\(server.id)")
        let object = (try? JSONSerialization.jsonObject(with: arguments.data(using: .utf8) ?? Data())) as? [String: Any] ?? [:]
        var args: [String: String] = [:]
        for (key, value) in object { args[key] = "\(value)" }
        do { result = try await MCPClient(server: server).call(name: tool.name, arguments: args) }
        catch { result = error.localizedDescription }
    }
}
