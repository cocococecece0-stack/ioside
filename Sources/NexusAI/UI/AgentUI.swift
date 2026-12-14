import SwiftUI

struct AgentsView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var scheme
    @State private var task = "Изучи проект, найди архитектурные проблемы и предложи исправления."
    @State private var selected: Set<AgentRole> = [.architect, .developer, .reviewer]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("AI-агенты").font(.system(size: 28, weight: .bold, design: .rounded))
                Text("Несколько ролей выполняют задачу последовательно, передавая результаты друг другу.")
                    .font(.subheadline).foregroundStyle(Theme.muted(scheme))

                Panel {
                    SectionTitle(title: "Задача")
                    TextEditor(text: $task)
                        .font(.system(size: 14)).frame(height: 100)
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

    private var roles: [AgentRole] {
        let ordered = AgentRole.allCases.filter { selected.contains($0) }
        return ordered.isEmpty ? [.architect] : ordered
    }
}
