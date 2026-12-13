import SwiftUI

struct RootView: View {
    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("Home", systemImage: "square.grid.2x2") }
            WorkspaceView()
                .tabItem { Label("Workspace", systemImage: "folder") }
            ChatView()
                .tabItem { Label("AI Chat", systemImage: "bubble.left.and.bubble.right") }
            ProviderView()
                .tabItem { Label("Providers", systemImage: "point.3.connected.trianglepath.dotted") }
        }
        .tint(Color.cyan)
    }
}

struct ChatView: View {
    @State private var messages: [ChatMessage] = []
    @State private var draft = ""
    @State private var sending = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            if messages.isEmpty {
                                ContentUnavailableView("Ask your model", systemImage: "sparkles", description: Text("Connect an OpenAI-compatible endpoint in Providers to begin."))
                                    .padding(.top, 60)
                            }
                            ForEach(messages) { message in
                                HStack {
                                    if message.role == .assistant { bubble(message.text, isAssistant: true); Spacer(minLength: 32) }
                                    else { Spacer(minLength: 32); bubble(message.text, isAssistant: false) }
                                }.id(message.id)
                            }
                            if sending, messages.last?.role == .user {
                                HStack { ProgressView().padding(12).background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16)); Spacer() }
                            }
                        }.padding(16)
                    }
                    .onChange(of: messages.count) { _, _ in
                        if let last = messages.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                    }
                }
                if let error { Text(error).font(.caption).foregroundStyle(.red).padding(.horizontal) }
                HStack(alignment: .bottom, spacing: 10) {
                    TextField("Message", text: $draft, axis: .vertical).lineLimit(1...5).padding(12).background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18))
                    Button { Task { await send() } } label: {
                        Group {
                            if sending {
                                ProgressView().tint(.black)
                            } else {
                                Image(systemName: "arrow.up").font(.headline).foregroundStyle(.black)
                            }
                        }
                        .frame(width: 42, height: 42)
                        .background(.cyan, in: Circle())
                    }.disabled(sending || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityLabel("Send message")
                }.padding()
            }
            .background(Color(uiColor: .systemBackground))
            .navigationTitle("AI Chat")
        }
    }

    private func bubble(_ text: String, isAssistant: Bool) -> some View {
        Text(text).textSelection(.enabled).padding(13)
            .background(isAssistant ? Color.secondary.opacity(0.12) : Color.cyan.opacity(0.2), in: RoundedRectangle(cornerRadius: 16))
            .containerRelativeFrame(.horizontal) { width, _ in min(width * 0.82, 520) }
    }

    @MainActor
    private func send() async {
        let prompt = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty, let key = try? KeychainStore.load(account: "custom-provider"), !key.isEmpty else {
            error = "Save a provider API key in Providers first."
            return
        }
        let base = UserDefaults.standard.string(forKey: "provider.baseURL") ?? "https://api.openai.com/v1"
        let model = UserDefaults.standard.string(forKey: "provider.model") ?? "gpt-4.1-mini"
        draft = ""
        error = nil
        messages.append(ChatMessage(role: .user, text: prompt))
        messages.append(ChatMessage(role: .assistant, text: ""))
        sending = true
        defer { sending = false }
        do {
            let history = messages.dropLast().map { ProviderMessage(role: $0.role.rawValue, content: $0.text) }
            try await OpenAICompatibleProvider(baseURL: base, apiKey: key).streamChat(model: model, messages: Array(history)) { delta in
                if let lastIndex = messages.indices.last { messages[lastIndex].text += delta }
            }
            if messages.last?.text.isEmpty == true { error = "The model returned no text." }
        } catch let caughtError { error = caughtError.localizedDescription }
    }
}

private struct ChatMessage: Identifiable {
    enum Role: String { case user, assistant }
    let id = UUID()
    let role: Role
    var text: String
}

struct HomeView: View {
    @EnvironmentObject private var workspace: WorkspaceStore

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("NEXUS").font(.system(size: 13, weight: .bold, design: .rounded)).tracking(3).foregroundStyle(.cyan)
                        Text("Your code,\nwithin reach.").font(.system(size: 34, weight: .bold, design: .rounded))
                        Text("A focused workspace for building with AI.").foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
                    .background(LinearGradient(colors: [Color.indigo.opacity(0.35), Color.cyan.opacity(0.12)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 24))

                    HStack {
                        Label("LOCAL WORKSPACE", systemImage: "folder.badge.gearshape")
                            .font(.caption.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
                        Spacer()
                        Circle().fill(workspace.projectURL == nil ? .orange : .green).frame(width: 8, height: 8)
                        Text(workspace.projectURL == nil ? "Not open" : "Ready").font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(16).background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))

                    NavigationLink(destination: WorkspaceView()) {
                        Label("Open project workspace", systemImage: "arrow.up.right.square")
                            .font(.headline).frame(maxWidth: .infinity).padding(16)
                            .background(.cyan.opacity(0.16), in: RoundedRectangle(cornerRadius: 16))
                    }.buttonStyle(.plain)
                }.padding(20)
            }
            .background(Color(uiColor: .systemBackground))
            .navigationTitle("Nexus AI")
        }
    }
}

struct WorkspaceView: View {
    @EnvironmentObject private var workspace: WorkspaceStore
    @State private var importing = false

    var body: some View {
        NavigationStack {
            Group {
                if workspace.projectURL == nil {
                    VStack(spacing: 16) {
                        Image(systemName: "folder.badge.plus").font(.system(size: 34)).foregroundStyle(.cyan)
                        Text("Open a project folder").font(.title3.weight(.semibold))
                        Text("NEXUS makes a private working copy on this iPhone.")
                            .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        Button { importing = true } label: {
                            Label("Choose folder", systemImage: "folder")
                                .font(.headline).frame(maxWidth: 280).padding(.vertical, 14)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(workspace.isImporting)
                        if workspace.isImporting { ProgressView("Copying project…").padding(.top, 4) }
                    }
                    .frame(maxWidth: 360)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(24)
                } else {
                    List(workspace.files, id: \.self) { url in
                        NavigationLink {
                            FileEditorView(fileURL: url)
                        } label: {
                            Label {
                                Text(url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                            } icon: {
                                Image(systemName: icon(for: url.pathExtension))
                            }
                        }
                    }
                    .listStyle(.plain)
                    .overlay(alignment: .bottom) {
                        if let error = workspace.errorMessage {
                            Text(error).font(.caption).foregroundStyle(.red).padding().frame(maxWidth: .infinity).background(.regularMaterial)
                        }
                    }
                }
            }
            .navigationTitle(workspace.projectURL?.lastPathComponent ?? "Workspace")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { importing = true } label: { Image(systemName: "folder.badge.plus") }
                        .accessibilityLabel("Import project folder")
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.folder], allowsMultipleSelection: false) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else {
                        workspace.errorMessage = "Files returned no folder. Try choosing the folder again."
                        return
                    }
                    workspace.importFolder(from: url)
                case .failure(let error):
                    if (error as NSError).code != CocoaError.userCancelled.rawValue {
                        workspace.errorMessage = "Files couldn't open that folder: \(error.localizedDescription)"
                    }
                }
            }
            .alert("Folder import", isPresented: Binding(
                get: { workspace.errorMessage != nil },
                set: { if !$0 { workspace.errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) { workspace.errorMessage = nil }
            } message: {
                Text(workspace.errorMessage ?? "The selected folder could not be opened.")
            }
        }
    }

    private func icon(for ext: String) -> String {
        switch ext.lowercased() {
        case "swift": "swift"
        case "md": "text.alignleft"
        case "json", "yaml", "yml", "toml": "curlybraces"
        case "png", "jpg", "jpeg", "svg": "photo"
        default: "doc.text"
        }
    }
}

struct FileEditorView: View {
    @EnvironmentObject private var workspace: WorkspaceStore
    let fileURL: URL
    @State private var text = ""
    @State private var status: String?

    var body: some View {
        VStack(spacing: 0) {
            TextEditor(text: $text)
                .font(.system(.body, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(8)
            if let status { Text(status).font(.caption).foregroundStyle(.secondary).padding(.bottom, 6) }
        }
        .background(Color(uiColor: .systemBackground))
        .navigationTitle(fileURL.lastPathComponent)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Save") {
                    do { try workspace.save(text, to: fileURL); status = "Saved" }
                    catch { status = error.localizedDescription }
                }
            }
        }
        .task {
            do { text = try workspace.read(fileURL) }
            catch { status = error.localizedDescription }
        }
    }
}

struct ProviderView: View {
    @State private var baseURL = UserDefaults.standard.string(forKey: "provider.baseURL") ?? "https://api.openai.com/v1"
    @State private var model = UserDefaults.standard.string(forKey: "provider.model") ?? "gpt-4.1-mini"
    @State private var apiKey = ""
    @State private var message = ""
    @State private var checking = false

    var body: some View {
        NavigationStack {
            Form {
                Section("OpenAI-compatible endpoint") {
                    TextField("Base URL", text: $baseURL).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("Model ID", text: $model).textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("API key", text: $apiKey).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Save connection") {
                        do {
                            guard !apiKey.isEmpty else { throw ProviderError.missingCredential }
                            try KeychainStore.save(apiKey, account: "custom-provider")
                            UserDefaults.standard.set(baseURL, forKey: "provider.baseURL")
                            UserDefaults.standard.set(model, forKey: "provider.model")
                            apiKey = ""
                            message = "Connection saved securely."
                        } catch { message = error.localizedDescription }
                    }
                    Button {
                        Task { await checkConnection() }
                    } label: {
                        if checking { ProgressView() } else { Text("Check connection") }
                    }
                    .disabled(checking)
                }
                Section {
                    Text("Use provider API credentials. Consumer ChatGPT or Claude subscriptions are not API credentials.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section {
                    Button("Remove saved API key", role: .destructive) {
                        do {
                            try KeychainStore.delete(account: "custom-provider")
                            message = "Saved API key removed from this device."
                        } catch { message = error.localizedDescription }
                    }
                }
                if !message.isEmpty { Section { Text(message).font(.footnote) } }
            }
            .scrollContentBackground(.hidden)
            .background(Color(uiColor: .systemBackground))
            .navigationTitle("Providers")
        }
    }

    @MainActor
    private func checkConnection() async {
        checking = true
        defer { checking = false }
        do {
            let credential: String
            if !apiKey.isEmpty {
                credential = apiKey
                try KeychainStore.save(apiKey, account: "custom-provider")
            } else if let stored = try KeychainStore.load(account: "custom-provider"), !stored.isEmpty {
                credential = stored
            } else {
                throw ProviderError.missingCredential
            }
            let count = try await OpenAICompatibleProvider(baseURL: baseURL, apiKey: credential).availableModelCount()
            message = "Connection succeeded. \(count) model(s) listed by endpoint."
        } catch { message = "Connection failed: \(error.localizedDescription)" }
    }
}
