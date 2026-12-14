import SwiftUI

struct ChatLine: Codable, Identifiable, Hashable {
    var id = UUID()
    let role: String
    var text: String
}

struct ChatSession: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    var lines: [ChatLine]
    var updated: Date
}

@MainActor
final class ChatStore: ObservableObject {
    @Published var sessions: [ChatSession] = []
    @Published var currentID: UUID?
    @Published var draft = ""
    @Published var sending = false
    @Published var error: String?
    @Published var mode = 0
    @Published var attachedFile: URL?

    private let defaults = UserDefaults.standard
    private let key = "nexus.chat.sessions"

    init() {
        if let data = defaults.data(forKey: key),
           let decoded = try? JSONDecoder().decode([ChatSession].self, from: data) {
            sessions = decoded
        }
        currentID = sessions.first?.id
    }

    var current: ChatSession? {
        get { sessions.first { $0.id == currentID } }
        set {
            guard let newValue else { return }
            if let index = sessions.firstIndex(where: { $0.id == newValue.id }) { sessions[index] = newValue }
        }
    }

    func newSession() {
        let session = ChatSession(title: "Новый чат", lines: [], updated: Date())
        sessions.insert(session, at: 0)
        currentID = session.id
        persist()
    }

    func send(provider: ProviderStore, workspace: WorkspaceStore) async {
        let prompt = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty else { return }
        guard let key = provider.key(), !key.isEmpty else {
            error = L10n.addKey
            return
        }
        guard let model = provider.selectedModel else {
            error = "Выберите модель в разделе «Модели»."
            return
        }
        if current == nil { newSession() }
        guard var session = current else { return }
        session.lines.append(ChatLine(role: "user", text: prompt))
        session.lines.append(ChatLine(role: "assistant", text: ""))
        session.title = session.lines.first.map { String($0.text.prefix(34)) } ?? "Чат"
        sessions[sessions.firstIndex(where: { $0.id == session.id })!] = session
        draft = ""
        error = nil
        sending = true
        defer { sending = false }

        var messages: [LLMMessage] = [.init(role: "system", content: systemPrompt(mode: mode))]
        if let file = attachedFile, let content = try? workspace.read(file) {
            messages.append(.init(role: "system", content: "Активный файл: \(workspace.relativePath(file))\n\(content.prefix(12000))"))
        }
        for line in session.lines.dropLast() {
            messages.append(.init(role: line.role, content: line.text))
        }
        do {
            let client = LLMClient(baseURL: provider.baseURL, apiKey: key, headers: provider.headers(for: provider.selectedProviderID))
            let result = try await client.complete(model: model.id, messages: messages) { delta in
                Task { @MainActor in
                    guard var current = self.current, let last = current.lines.indices.last else { return }
                    current.lines[last].text += delta
                    self.current = current
                }
            }
            // Reasoning-only / tool-only streams never fire onDelta: fill the
            // bubble from the final result instead of leaving an empty reply.
            if let current = current, let last = current.lines.indices.last,
               current.lines[last].text.isEmpty, !result.text.isEmpty {
                var updated = current
                updated.lines[last].text = result.text
                self.current = updated
            }
            persist()
        } catch {
            self.error = error.localizedDescription
        }
    }

    func stop() {
        sending = false
        error = "Генерация остановлена."
    }

    func clear() {
        sessions.removeAll()
        currentID = nil
        persist()
    }

    private func systemPrompt(mode: Int) -> String {
        switch mode {
        case 1: return "Ты архитектор. Сначала дай структурированный план с шагами и рисками. Отвечай по-русски."
        case 2: return "Ты агент по внесению изменений. Когда создаёшь или меняешь файл, выдавай его ПОЛНЫЙ код в блоке ```<язык> ... ``` — пользователь применит код кнопками под блоком прямо в проект. Отвечай по-русски."
        case 3: return "Ты ревьюер кода. Находи ошибки, уязвимости и предлагай исправления. Отвечай по-русски."
        case 4: return "Ты отладчик. Анализируй ошибки и предлагай проверяемые гипотезы. Отвечай по-русски."
        default: return "Ты помощник разработчика. Отвечай кратко и по делу, на русском языке."
        }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(sessions) { defaults.set(data, forKey: key) }
    }
}

struct ChatView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var scheme
    @StateObject private var store = ChatStore()
    @State private var showSessions = false
    @State private var showModels = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        if store.current?.lines.isEmpty ?? true { emptyState }
                        ForEach(store.current?.lines ?? []) { line in
                            bubble(line).id(line.id)
                        }
                        if store.sending {
                            HStack { ProgressView().controlSize(.small); Text("Генерация…").font(.caption) }
                        }
                    }
                    .padding(14)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: store.current?.lines.last?.text) { _, _ in
                    if let id = store.current?.lines.last?.id { withAnimation { proxy.scrollTo(id, anchor: .bottom) } }
                }
            }
            if let error = store.error {
                Text(error).font(.caption).foregroundStyle(Theme.red)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14)
            }
            composer
        }
        .nexusBackground()
        .navigationTitle(L10n.chat)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                HStack {
                    Button { store.newSession() } label: { Image(systemName: "square.and.pencil") }
                    Button { showSessions = true } label: { Image(systemName: "clock.arrow.circlepath") }
                }
            }
        }
        .sheet(isPresented: $showSessions) { sessionsSheet }
        .sheet(isPresented: $showModels) { ModelsView() }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(0..<L10n.modes.count, id: \.self) { index in
                    Button { store.mode = index } label: {
                        Label(L10n.modes[index], systemImage: store.mode == index ? "checkmark" : "")
                    }
                }
            } label: {
                Label(L10n.modes[store.mode], systemImage: "slider.horizontal.3").font(.caption.weight(.semibold))
            }
            Spacer(minLength: 0)
            Button { showModels = true } label: {
                Text(state.provider.selectedModel?.name ?? L10n.chooseModel)
                    .font(.caption.weight(.semibold)).lineLimit(1).truncationMode(.middle)
            }
            StatusDot(active: state.provider.key() != nil)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(Theme.surface(scheme))
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "sparkles").font(.system(size: 26)).foregroundStyle(Theme.accent)
                .frame(width: 60, height: 60).background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
            Text("Что будем делать?").font(.system(size: 22, weight: .bold, design: .rounded))
            Text("Задайте вопрос или опишите задачу — агенты помогут с кодом.")
                .font(.subheadline).foregroundStyle(Theme.muted(scheme)).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 40)
    }

    private func bubble(_ line: ChatLine) -> some View {
        HStack(alignment: .top) {
            if line.role == "user" { Spacer(minLength: 36) }
            if line.role == "assistant" {
                VStack(alignment: .leading, spacing: 8) {
                    if line.text.isEmpty {
                        Text("…").font(.system(size: 14))
                    }
                    ForEach(Array(ChatCodeParser.parse(line.text).enumerated()), id: \.offset) { _, segment in
                        switch segment {
                        case .text(let text):
                            Text(text).font(.system(size: 14)).textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        case .code(let language, let code):
                            CodeBlockCard(language: language, code: code, workspace: state.workspace)
                        }
                    }
                }
                .padding(.horizontal, 13).padding(.vertical, 10)
                .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 15))
                .overlay(RoundedRectangle(cornerRadius: 15).stroke(Theme.border(scheme), lineWidth: 1))
            } else {
                Text(line.text)
                    .font(.system(size: 14)).textSelection(.enabled)
                    .padding(.horizontal, 13).padding(.vertical, 10)
                    .background(Theme.accent.opacity(0.17), in: RoundedRectangle(cornerRadius: 15))
                    .overlay(RoundedRectangle(cornerRadius: 15).stroke(Theme.border(scheme), lineWidth: 1))
            }
            if line.role == "assistant" { Spacer(minLength: 22) }
        }
    }

    private var composer: some View {
        VStack(spacing: 6) {
            if let file = store.attachedFile {
                HStack {
                    Label(state.workspace.relativePath(file), systemImage: "paperclip").font(.caption)
                    Spacer()
                    Button { store.attachedFile = nil } label: { Image(systemName: "xmark") }
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Theme.surface2(scheme), in: RoundedRectangle(cornerRadius: 10))
            }
            HStack(alignment: .bottom, spacing: 9) {
                Menu {
                    Button { store.attachedFile = state.workspace.files.first } label: { Label("Прикрепить файл проекта", systemImage: "doc") }
                    Button { store.attachedFile = nil } label: { Label("Убрать вложение", systemImage: "xmark") }
                } label: { Image(systemName: "paperclip").font(.system(size: 17)).foregroundStyle(Theme.accent) }
                TextField("Сообщение…", text: $store.draft, axis: .vertical)
                    .font(.system(size: 14)).lineLimit(1...5).focused($focused)
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.border(scheme), lineWidth: 1))
                Button {
                    if store.sending { store.stop() }
                    else { focused = false; Task { await store.send(provider: state.provider, workspace: state.workspace) } }
                } label: {
                    Image(systemName: store.sending ? "stop.fill" : "arrow.up").font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white).frame(width: 42, height: 42)
                        .background(Theme.accent, in: RoundedRectangle(cornerRadius: 13))
                }
                .disabled(!store.sending && store.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(Theme.background(scheme))
    }

    private var sessionsSheet: some View {
        NavigationStack {
            List {
                ForEach(store.sessions) { session in
                    Button {
                        store.currentID = session.id
                        showSessions = false
                    } label: {
                        VStack(alignment: .leading) {
                            Text(session.title).lineLimit(1)
                            Text(session.updated, style: .relative).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .onDelete { indexSet in
                    store.sessions.remove(atOffsets: indexSet)
                    if store.current == nil { store.currentID = store.sessions.first?.id }
                }
            }
            .navigationTitle("История чатов")
            .toolbar { Button(L10n.ok) { showSessions = false } }
        }
        .presentationDetents([.medium, .large])
    }
}
