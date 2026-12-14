import SwiftUI

struct AgentsView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var scheme
    @State private var task = "Изучи проект, найди архитектурные проблемы и предложи исправления."
    @State private var selected: Set<AgentRole> = [.architect, .developer, .reviewer]
    @State private var templateStatus: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("AI-агенты").font(.system(size: 28, weight: .bold, design: .rounded))
                Text("Несколько ролей выполняют задачу последовательно, передавая результаты друг другу.")
                    .font(.subheadline).foregroundStyle(Theme.muted(scheme))

                Panel {
                    SectionTitle(title: "Песочницы и шаблоны".uppercased())
                    NavigationLink {
                        FlappyAgentSandboxView(llmDecisionHandler: makeGameHandler())
                            .navigationTitle("Игровая песочница")
                            .navigationBarTitleDisplayMode(.inline)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "gamecontroller.fill").foregroundStyle(Theme.accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Flappy: агент видит кадр и жмёт flap/noop").font(.subheadline.weight(.semibold))
                                Text("Локальный бот без токенов или AI на выбранной модели")
                                    .font(.caption).foregroundStyle(Theme.muted(scheme))
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.muted(scheme))
                        }
                    }
                    Button { createHTMLGameTemplate() } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "plus.square.on.square").foregroundStyle(Theme.accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Создать HTML-игру flappy.html в проекте").font(.subheadline.weight(.semibold))
                                Text("Браузерная игра на Canvas: открыть в Проектах, глаз — превью")
                                    .font(.caption).foregroundStyle(Theme.muted(scheme))
                            }
                            Spacer()
                        }
                    }
                    .buttonStyle(.plain)
                    if let templateStatus {
                        Text(templateStatus).font(.caption).foregroundStyle(Theme.green)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Panel {
                    SectionTitle(title: "Задача")
                    TextEditor(text: $task)
                        .font(.system(size: 14)).frame(height: 78)
                        .scrollContentBackground(.hidden)
                        .background(Theme.surface2(scheme), in: RoundedRectangle(cornerRadius: 10))
                    Toggle("Автоматически подтверждать запись файлов", isOn: $state.autoApproveTools)
                        .font(.caption).toggleStyle(.switch)
                    PrimaryButton(title: L10n.runAgent, icon: "play.fill", busy: state.agent.isRunning) {
                        Task { await state.agent.start(task: task, roles: roles, autoApprove: state.autoApproveTools) }
                    }
                    if state.agent.isRunning {
                        Button(L10n.stop) { state.agent.stop() }
                            .foregroundStyle(Theme.red)
                    }
                }

                Panel {
                    SectionTitle(title: "Роли")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140))], spacing: 8) {
                        ForEach(AgentRole.allCases) { role in
                            Button {
                                if selected.contains(role) { selected.remove(role) } else { selected.insert(role) }
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: selected.contains(role) ? "checkmark.circle.fill" : "circle")
                                    Text(role.title).font(.caption.weight(.semibold))
                                }
                                .padding(.horizontal, 10).frame(height: 34)
                                .background(selected.contains(role) ? Theme.accent.opacity(0.16) : Theme.surface2(scheme),
                                            in: RoundedRectangle(cornerRadius: 10))
                                .foregroundStyle(selected.contains(role) ? Theme.accent : Theme.muted(scheme))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if let error = state.agent.errorMessage {
                    Text(error).font(.caption).foregroundStyle(Theme.red)
                }

                ForEach(state.agent.runs) { run in
                    Panel {
                        HStack {
                            Text(run.task).font(.subheadline.weight(.semibold)).lineLimit(2)
                            Spacer()
                            StatusDot(active: run.finished)
                        }
                        ForEach(run.steps) { step in
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: step.status == "ошибка" ? "xmark.circle.fill" : "checkmark.circle.fill")
                                    .foregroundStyle(step.status == "ошибка" ? Theme.red : Theme.green)
                                    .font(.caption)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(step.title).font(.caption.weight(.medium))
                                    if !step.detail.isEmpty {
                                        Text(step.detail).font(.caption2).foregroundStyle(Theme.muted(scheme))
                                            .lineLimit(4).textSelection(.enabled)
                                    }
                                }
                            }
                        }
                        if !run.changedFiles.isEmpty {
                            Text("Изменены: \(run.changedFiles.joined(separator: ", "))")
                                .font(.caption2).foregroundStyle(Theme.orange)
                        }
                        if !run.report.isEmpty {
                            Divider().background(Theme.border(scheme))
                            Text(run.report).font(.caption).textSelection(.enabled)
                        }
                    }
                }
            }
            .padding(16)
        }
        .scrollIndicators(.hidden)
        .nexusBackground()
        .navigationTitle(L10n.agents)
        .navigationBarTitleDisplayMode(.inline)
        .alert("Подтверждение", isPresented: Binding(
            get: { state.agent.pendingApproval != nil },
            set: { if !$0 { state.agent.pendingApproval?.reject() } }
        )) {
            Button("Разрешить") { state.agent.pendingApproval?.approve() }
            Button(L10n.cancel, role: .cancel) { state.agent.pendingApproval?.reject() }
        } message: {
            Text(state.agent.pendingApproval?.title ?? "")
        }
    }

    /// Builds the LLM decision closure for the game sandbox from the
    /// currently selected provider/model. Captures only Sendable values.
    private func makeGameHandler() -> ((FlappyGameSnapshot) async throws -> FlappyAgentAction)? {
        guard let key = state.provider.key(), !key.isEmpty,
              let model = state.provider.selectedModel else { return nil }
        let baseURL = state.provider.baseURL
        let headers = state.provider.headers(for: state.provider.selectedProviderID)
        let modelID = model.id
        return { snapshot in
            guard let data = try? JSONEncoder().encode(snapshot),
                  let json = String(data: data, encoding: .utf8) else { return .noop }
            let prompt = """
            Ты управляешь птицей в Flappy Bird (поле 340x440, y растёт вниз). Состояние кадра (JSON): \(json)
            Центр проёма следующей трубы = (gapTopY + gapBottomY) / 2. Труба уже близко, если nextPipeX < 220.
            Правило: если nextPipeX < 220 и birdY > центра проёма + 10 — ответь flap. Если birdY < gapTopY + 18 и velocity > 0 — flap не нужен.
            Ответь ровно одним словом: flap или noop.
            """
            let client = LLMClient(baseURL: baseURL, apiKey: key, headers: headers)
            let result = try await client.complete(
                model: modelID,
                messages: [.init(role: "user", content: prompt)],
                stream: false)
            return result.text.lowercased().contains("flap") ? .flap : .noop
        }
    }

    private func createHTMLGameTemplate() {
        guard let url = Bundle.main.url(forResource: "flappy", withExtension: "html"),
              let template = try? String(contentsOf: url, encoding: .utf8) else {
            templateStatus = "Шаблон не найден в бандле приложения."
            return
        }
        do {
            let file = try state.workspace.createFile(named: "flappy.html")
            try state.workspace.save(template, to: file)
            templateStatus = "Создан flappy.html в проекте. Откройте его в «Проектах» и нажмите глаз для превью."
        } catch {
            templateStatus = "Ошибка: \(error.localizedDescription)"
        }
    }

    private var roles: [AgentRole] {
        let ordered = AgentRole.allCases.filter { selected.contains($0) }
        return ordered.isEmpty ? [.architect] : ordered
    }
}
