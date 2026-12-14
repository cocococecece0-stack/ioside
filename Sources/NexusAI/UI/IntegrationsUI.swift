import SwiftUI

// MARK: - Terminal

struct TerminalView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var scheme
    @State private var command = ""
    @State private var historyPick = 0
    @State private var endpoint = ""
    @State private var token = ""
    @State private var serverEnabled = false
    @State private var showServerSettings = false
    @FocusState private var inputFocused: Bool

    private var cli: MultiEngineCLIRunner { state.cli }

    var body: some View {
        VStack(spacing: 0) {
            statusBar
            if showServerSettings { serverSettingsPanel }
            output
            inputBar
        }
        .nexusBackground()
        .navigationTitle(L10n.terminal)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showServerSettings.toggle() } label: {
                    Image(systemName: "server.rack").foregroundStyle(Theme.accent)
                }
                .accessibilityLabel("Настройки удалённого сервера")
            }
        }
        .onAppear {
            endpoint = cli.remoteEndpoint.urlString
            token = cli.remoteEndpoint.bearerToken
            serverEnabled = cli.remoteEndpoint.enabled
            historyPick = max(0, cli.commandHistory.count)
            if cli.logs.isEmpty {
                Task { _ = await cli.run("help") }
            }
        }
    }

    private var statusBar: some View {
        HStack(spacing: 8) {
            StatusDot(active: cli.remoteEndpoint.enabled)
            Text(cli.activeEngineSummary)
                .font(.caption.weight(.semibold)).lineLimit(1)
            Spacer()
            Text("/" + (cli.currentSubpath.isEmpty ? "" : cli.currentSubpath))
                .font(.caption.monospaced()).foregroundStyle(Theme.muted(scheme)).lineLimit(1)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(Theme.surface(scheme))
    }

    private var serverSettingsPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Удалённый сервер (опционально)")
                .font(.caption.weight(.bold)).foregroundStyle(Theme.accent)
            TextField("http://хост:8788/execute", text: $endpoint)
                .textInputAutocapitalization(.never).keyboardType(.URL).autocorrectionDisabled()
                .font(.caption.monospaced())
            SecureField("Токен сервера (хранится в Keychain)", text: $token)
                .font(.caption)
            Toggle("Сервер включён", isOn: $serverEnabled).font(.caption)
            Text("iOS не запускает bash/gcc/python локально: тяжёлые команды делегируются серверу через 'remote <команда>'. Локально работают файловые команды и 'js <код>' (JavaScriptCore).")
                .font(.caption2).foregroundStyle(Theme.muted(scheme))
                .fixedSize(horizontal: false, vertical: true)
            Button("Сохранить настройки сервера") {
                cli.updateRemoteEndpoint(RemoteRunnerEndpoint(urlString: endpoint, bearerToken: token, enabled: serverEnabled))
                state.remoteURL = endpoint
            }
            .font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
        }
        .padding(12)
        .background(Theme.surface2(scheme))
    }

    private var output: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(cli.logs) { entry in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text("❯ " + entry.command)
                                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Theme.accent)
                                Spacer()
                                Text(entry.engine)
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .foregroundStyle(Theme.muted(scheme))
                            }
                            if !entry.output.isEmpty {
                                Text(entry.output)
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(entry.isError ? Theme.red : Theme.text(scheme))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .textSelection(.enabled)
                            }
                        }
                        .id(entry.id)
                    }
                    if cli.isBusy {
                        HStack { ProgressView().controlSize(.small); Text("Выполняется…").font(.caption) }
                    }
                }
                .padding(12)
            }
            .scrollIndicators(.hidden)
            .onChange(of: cli.logs.count) { _, _ in
                if let last = cli.logs.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
            }
        }
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            Button { historyStep(-1) } label: { Image(systemName: "chevron.up") }
                .disabled(cli.commandHistory.isEmpty)
                .accessibilityLabel("Предыдущая команда")
            Button { historyStep(1) } label: { Image(systemName: "chevron.down") }
                .disabled(cli.commandHistory.isEmpty)
                .accessibilityLabel("Следующая команда")
            TextField("help, ls, js 1+2, remote pytest…", text: $command)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .font(.system(size: 13, design: .monospaced))
                .focused($inputFocused)
                .onSubmit { submit() }
            Button("Run") { submit() }
                .buttonStyle(.borderedProminent).tint(Theme.accent)
                .disabled(command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || cli.isBusy)
        }
        .padding(10)
        .background(Theme.surface(scheme))
    }

    private func historyStep(_ delta: Int) {
        guard !cli.commandHistory.isEmpty else { return }
        historyPick = min(cli.commandHistory.count, max(0, historyPick + delta))
        command = historyPick < cli.commandHistory.count ? cli.commandHistory[historyPick] : ""
    }

    private func submit() {
        let text = command
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        command = ""
        inputFocused = false
        Task {
            let result = await cli.run(text)
            historyPick = max(0, cli.commandHistory.count)
            _ = result
            // Local file commands may have changed the project tree.
            state.workspace.refresh()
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
    @State private var newRepoName = ""
    @State private var workflowFile = "ios.yml"
    @State private var runs: [GitHubWorkflowRun] = []
    @State private var jobs: [GitHubJob] = []
    @State private var selectedRunID: Int64?
    @State private var jobLogText = ""
    @State private var busyAction = false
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
                    actionsPanel
                }
            }
            .padding(16)
        }
        .scrollIndicators(.hidden)
        .nexusBackground()
        .navigationTitle(L10n.github)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var actionsPanel: some View {
        Panel {
            SectionTitle(title: "GitHub Actions")
            Text("Создайте репозиторий, запушьте файлы текущего проекта, запустите workflow и прочитайте логи шагов прямо здесь.")
                .font(.caption2).foregroundStyle(Theme.muted(scheme))
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                TextField("Имя нового репозитория", text: $newRepoName)
                    .textInputAutocapitalization(.never).font(.caption)
                Button("Создать") { Task { await createRepo() } }
                    .font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                    .disabled(newRepoName.isEmpty || busyAction)
            }
            HStack(spacing: 8) {
                TextField("workflow.yml", text: $workflowFile)
                    .textInputAutocapitalization(.never).font(.caption.monospaced())
                Button("Запустить") { Task { await dispatchSelected() } }
                    .font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                    .disabled(selectedRepo.isEmpty || busyAction)
            }
            Button { Task { await pushProject() } } label: {
                Label(busyAction ? "Отправка на GitHub…" : "Запушить файлы проекта в \(selectedRepo.isEmpty ? "репозиторий" : selectedRepo) (main)",
                      systemImage: "arrow.up.circle")
                    .font(.caption.weight(.semibold))
            }
            .disabled(selectedRepo.isEmpty || busyAction)
            Button { Task { await loadRuns() } } label: {
                Label("Показать сборки (Actions)", systemImage: "arrow.triangle.2.circlepath")
                    .font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
            }
            .disabled(selectedRepo.isEmpty || busyAction)

            ForEach(runs) { run in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(run.name ?? "Workflow \(run.id)").font(.caption.weight(.semibold)).lineLimit(1)
                        Spacer()
                        Text(run.conclusion ?? run.status ?? "").font(.caption2.monospaced())
                            .foregroundStyle(run.conclusion == "success" ? Theme.green : Theme.orange)
                    }
                    Text("\(run.headBranch ?? "—") · \(run.createdAt ?? "")").font(.caption2).foregroundStyle(Theme.muted(scheme))
                    Button("Шаги и логи") { Task { await loadJobs(run) } }
                        .font(.caption2.weight(.semibold)).foregroundStyle(Theme.accent)
                }
                .padding(.vertical, 5)
            }
            ForEach(jobs) { job in
                HStack {
                    Text(job.name).font(.caption).lineLimit(1)
                    Spacer()
                    Text(job.conclusion ?? job.status ?? "").font(.caption2.monospaced()).foregroundStyle(Theme.muted(scheme))
                    Button("Лог") { Task { await loadJobLog(job) } }
                        .font(.caption2.weight(.semibold)).foregroundStyle(Theme.accent)
                }
                .padding(.vertical, 3)
            }
            if !jobLogText.isEmpty {
                Text(jobLogText)
                    .font(.system(size: 10, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(Theme.surface2(scheme), in: RoundedRectangle(cornerRadius: 10))
            }
        }
    }

    private func createRepo() async {
        guard let token else { return }
        busyAction = true
        defer { busyAction = false }
        do {
            let repo = try await GitHubClient(clientID: state.githubClientID, token: token)
                .createRepository(name: newRepoName, description: "Создано из IIde", isPrivate: true)
            selectedRepo = repo.fullName
            newRepoName = ""
            message = "Репозиторий создан: \(repo.fullName)"
            await loadRepos()
        } catch { message = error.localizedDescription }
    }

    private func pushProject() async {
        guard let token, !selectedRepo.isEmpty else { return }
        busyAction = true
        defer { busyAction = false }
        var files: [(path: String, content: String)] = []
        for file in state.workspace.files.prefix(60) {
            if let content = try? state.workspace.read(file), content.count <= 200_000 {
                files.append((path: state.workspace.relativePath(file), content: content))
            }
        }
        guard !files.isEmpty else {
            message = "Нет текстовых файлов для пуша (откройте проект в разделе «Проекты»)."
            return
        }
        do {
            let pushed = try await GitHubClient(clientID: state.githubClientID, token: token)
                .pushTextFiles(repo: selectedRepo, branch: "main", files: files, message: "IIde: обновление проекта")
            message = "Запушено файлов: \(pushed) в \(selectedRepo) (main)"
        } catch { message = error.localizedDescription }
    }

    private func dispatchSelected() async {
        guard let token, !selectedRepo.isEmpty else { return }
        busyAction = true
        defer { busyAction = false }
        do {
            try await GitHubClient(clientID: state.githubClientID, token: token)
                .dispatchWorkflow(repo: selectedRepo, workflowFile: workflowFile, ref: "main")
            message = "Workflow \(workflowFile) запущен в \(selectedRepo)"
            await loadRuns()
        } catch { message = error.localizedDescription }
    }

    private func loadRuns() async {
        guard let token, !selectedRepo.isEmpty else { return }
        do {
            runs = try await GitHubClient(clientID: state.githubClientID, token: token).workflowRuns(repo: selectedRepo)
            jobs = []
            jobLogText = ""
        } catch { message = error.localizedDescription }
    }

    private func loadJobs(_ run: GitHubWorkflowRun) async {
        guard let token, !selectedRepo.isEmpty else { return }
        selectedRunID = run.id
        do {
            jobs = try await GitHubClient(clientID: state.githubClientID, token: token).jobs(runID: run.id, repo: selectedRepo)
        } catch { message = error.localizedDescription }
    }

    private func loadJobLog(_ job: GitHubJob) async {
        guard let token, !selectedRepo.isEmpty else { return }
        do {
            jobLogText = try await GitHubClient(clientID: state.githubClientID, token: token).jobLog(jobID: job.id, repo: selectedRepo)
        } catch { message = error.localizedDescription }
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
