import SwiftUI

private enum NexusStyle {
    static let canvas = Color(uiColor: .systemGroupedBackground)
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
    static let accent = Color(red: 0.36, green: 0.40, blue: 0.96)
    static let separator = Color.primary.opacity(0.08)
    static let muted = Color.secondary
}

private struct PageColumn<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                content
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 26)
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(NexusStyle.canvas.ignoresSafeArea())
    }
}

private struct Eyebrow: View {
    let title: String

    var body: some View {
        Text(title.uppercased())
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .tracking(1.3)
            .foregroundStyle(NexusStyle.muted)
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("Home", systemImage: "square.grid.2x2.fill") }
            WorkspaceView()
                .tabItem { Label("Code", systemImage: "chevron.left.forwardslash.chevron.right") }
            ChatView()
                .tabItem { Label("Assistant", systemImage: "sparkles") }
            ProviderView()
                .tabItem { Label("Provider", systemImage: "point.3.connected.trianglepath.dotted") }
        }
        .tint(NexusStyle.accent)
        .toolbarBackground(.visible, for: .tabBar)
    }
}

struct HomeView: View {
    @EnvironmentObject private var workspace: WorkspaceStore

    var body: some View {
        NavigationStack {
            PageColumn {
                HStack(spacing: 11) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 13).fill(NexusStyle.accent)
                        Image(systemName: "chevron.left.forwardslash.chevron.right")
                            .font(.system(size: 16, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 42, height: 42)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("NEXUS").font(.system(size: 17, weight: .heavy, design: .rounded)).tracking(1.1)
                        Text("MOBILE DEV STUDIO").font(.system(size: 9, weight: .semibold, design: .rounded)).tracking(1.1).foregroundStyle(.secondary)
                    }
                    Spacer()
                    NavigationLink { ProviderView() } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.primary)
                            .frame(width: 42, height: 42)
                            .background(NexusStyle.card, in: Circle())
                    }
                    .accessibilityLabel("Provider settings")
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(workspace.projectURL == nil ? "Your next build\nstarts here." : "Welcome back.")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .tracking(-0.7)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(workspace.projectURL == nil
                         ? "Open a codebase or start a conversation with your model."
                         : "Your workspace is ready when you are.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 4)

                projectCard

                VStack(alignment: .leading, spacing: 12) {
                    Eyebrow(title: "Quick access")
                    HStack(spacing: 12) {
                        NavigationLink { WorkspaceView() } label: {
                            quickAction(title: "Open code", subtitle: "Browse project files", icon: "folder", color: NexusStyle.accent)
                        }
                        NavigationLink { ChatView() } label: {
                            quickAction(title: "Ask AI", subtitle: "Start a conversation", icon: "sparkles", color: .orange)
                        }
                    }
                }

                HStack(spacing: 10) {
                    Image(systemName: "lock.shield.fill").foregroundStyle(.green)
                    Text("Projects stay in this app until you choose to share them.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(NexusStyle.card, in: RoundedRectangle(cornerRadius: 16))
            }
            .navigationTitle("NEXUS")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    @ViewBuilder
    private var projectCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("WORKSPACE", systemImage: "square.stack.3d.up.fill")
                    .font(.system(size: 11, weight: .bold, design: .rounded)).tracking(0.8)
                    .foregroundStyle(NexusStyle.accent)
                Spacer()
                Circle().fill(workspace.projectURL == nil ? Color.secondary.opacity(0.45) : Color.green)
                    .frame(width: 7, height: 7)
                Text(workspace.projectURL == nil ? "No project" : "Ready")
                    .font(.caption.weight(.medium)).foregroundStyle(.secondary)
            }

            if let project = workspace.projectURL {
                HStack(alignment: .center, spacing: 13) {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 21)).foregroundStyle(NexusStyle.accent)
                        .frame(width: 48, height: 48)
                        .background(NexusStyle.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(project.lastPathComponent).font(.headline).lineLimit(1).truncationMode(.middle)
                        Text("\(workspace.files.count) files · Local copy")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    NavigationLink { WorkspaceView() } label: {
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 38, height: 38)
                            .background(NexusStyle.accent, in: Circle())
                    }
                    .accessibilityLabel("Open workspace")
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Bring a project into your workspace")
                        .font(.system(size: 19, weight: .semibold, design: .rounded))
                    Text("Choose a folder from Files. NEXUS creates a private working copy on this iPhone.")
                        .font(.subheadline).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    NavigationLink { WorkspaceView() } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "folder.badge.plus")
                            Text("Choose project folder")
                            Spacer()
                            Image(systemName: "arrow.right").font(.caption.weight(.bold))
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 15)
                        .frame(height: 48)
                        .background(NexusStyle.accent, in: RoundedRectangle(cornerRadius: 14))
                    }
                }
            }
        }
        .padding(18)
        .background {
            RoundedRectangle(cornerRadius: 22)
                .fill(NexusStyle.card.gradient)
                .overlay(alignment: .topTrailing) {
                    Circle().fill(NexusStyle.accent.opacity(0.08)).frame(width: 110, height: 110).blur(radius: 1).offset(x: 28, y: -38).clipped()
                }
        }
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(NexusStyle.separator, lineWidth: 1))
    }

    private func quickAction(title: String, subtitle: String, icon: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 34, height: 34)
                .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
        .padding(14)
        .background(NexusStyle.card, in: RoundedRectangle(cornerRadius: 17))
        .overlay(RoundedRectangle(cornerRadius: 17).stroke(NexusStyle.separator, lineWidth: 1))
    }
}

struct WorkspaceView: View {
    @EnvironmentObject private var workspace: WorkspaceStore
    @State private var importing = false
    @State private var searchText = ""

    private var visibleFiles: [URL] {
        guard !searchText.isEmpty else { return workspace.files }
        return workspace.files.filter { $0.lastPathComponent.localizedCaseInsensitiveContains(searchText) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if workspace.projectURL == nil {
                    PageColumn {
                        VStack(alignment: .leading, spacing: 20) {
                            Eyebrow(title: "Project workspace")
                            Image(systemName: "folder.badge.plus")
                                .font(.system(size: 27, weight: .medium))
                                .foregroundStyle(NexusStyle.accent)
                                .frame(width: 60, height: 60)
                                .background(NexusStyle.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 19))
                            VStack(alignment: .leading, spacing: 7) {
                                Text("Open your codebase")
                                    .font(.system(size: 27, weight: .bold, design: .rounded)).tracking(-0.4)
                                Text("Pick a folder in Files. NEXUS copies it into app storage so you can browse and edit on your iPhone.")
                                    .font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                            Button { importing = true } label: {
                                HStack(spacing: 10) {
                                    if workspace.isImporting { ProgressView().tint(.white) }
                                    else { Image(systemName: "folder") }
                                    Text(workspace.isImporting ? "Copying project…" : "Choose folder")
                                    Spacer()
                                    if !workspace.isImporting { Image(systemName: "arrow.right").font(.caption.weight(.bold)) }
                                }
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 16)
                                .frame(height: 52)
                                .background(NexusStyle.accent, in: RoundedRectangle(cornerRadius: 15))
                            }
                            .disabled(workspace.isImporting)
                            .accessibilityHint("Opens Files to choose a project folder")

                            if workspace.isImporting {
                                Label("Large folders can take a moment to copy", systemImage: "clock")
                                    .font(.caption).foregroundStyle(.secondary)
                            }

                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: "lock.fill").foregroundStyle(.green)
                                Text("Your original folder is left untouched. Changes are saved to the NEXUS copy.")
                                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(NexusStyle.card, in: RoundedRectangle(cornerRadius: 15))
                        }
                        .padding(18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(NexusStyle.card, in: RoundedRectangle(cornerRadius: 23))
                    }
                } else {
                    projectFiles
                }
            }
            .navigationTitle(workspace.projectURL?.lastPathComponent ?? "Workspace")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if workspace.isImporting {
                        ProgressView().controlSize(.small)
                    } else {
                        Button { importing = true } label: {
                            Image(systemName: "folder.badge.plus").foregroundStyle(NexusStyle.accent)
                        }
                        .accessibilityLabel("Import another project")
                    }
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

    private var projectFiles: some View {
        PageColumn {
            HStack(spacing: 12) {
                Image(systemName: "folder.fill")
                    .font(.system(size: 19)).foregroundStyle(NexusStyle.accent)
                    .frame(width: 44, height: 44)
                    .background(NexusStyle.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 3) {
                    Text(workspace.projectURL?.lastPathComponent ?? "Project").font(.headline).lineLimit(1).truncationMode(.middle)
                    Text("LOCAL WORKSPACE · \(workspace.files.count) FILES")
                        .font(.system(size: 9, weight: .bold, design: .rounded)).tracking(0.8).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Circle().fill(.green).frame(width: 7, height: 7)
                Text("Local").font(.caption.weight(.medium)).foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search files", text: $searchText)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                if !searchText.isEmpty {
                    Button { searchText = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                        .accessibilityLabel("Clear search")
                }
            }
            .font(.subheadline)
            .padding(.horizontal, 14)
            .frame(height: 46)
            .background(NexusStyle.card, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(NexusStyle.separator, lineWidth: 1))

            HStack {
                Eyebrow(title: "Files")
                Spacer()
                Text("\(visibleFiles.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }

            if visibleFiles.isEmpty {
                VStack(spacing: 9) {
                    Image(systemName: searchText.isEmpty ? "doc.text" : "magnifyingglass")
                        .font(.system(size: 21)).foregroundStyle(.secondary)
                    Text(searchText.isEmpty ? "This folder has no visible files" : "No matching files")
                        .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 32)
                .background(NexusStyle.card, in: RoundedRectangle(cornerRadius: 18))
            } else {
                VStack(spacing: 0) {
                    ForEach(visibleFiles, id: \.self) { url in
                        NavigationLink { FileEditorView(fileURL: url) } label: {
                            fileRow(url)
                        }
                        .buttonStyle(.plain)
                        if url != visibleFiles.last {
                            Divider().padding(.leading, 58)
                        }
                    }
                }
                .padding(.horizontal, 13)
                .background(NexusStyle.card, in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(NexusStyle.separator, lineWidth: 1))
            }
        }
    }

    private func fileRow(_ url: URL) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon(for: url.pathExtension))
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(fileColor(for: url.pathExtension))
                .frame(width: 36, height: 36)
                .background(fileColor(for: url.pathExtension).opacity(0.11), in: RoundedRectangle(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 3) {
                Text(url.lastPathComponent).font(.system(size: 14, weight: .medium, design: .monospaced))
                    .lineLimit(1).truncationMode(.middle).foregroundStyle(.primary)
                Text(relativeParent(for: url)).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(.tertiary)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    private func relativeParent(for url: URL) -> String {
        guard let root = workspace.projectURL else { return "" }
        let parent = url.deletingLastPathComponent().lastPathComponent
        return parent == root.lastPathComponent ? "root" : parent
    }

    private func icon(for ext: String) -> String {
        switch ext.lowercased() {
        case "swift": "swift"
        case "md", "txt": "doc.text"
        case "json", "yaml", "yml", "toml": "curlybraces"
        case "png", "jpg", "jpeg", "svg": "photo"
        case "js", "jsx", "ts", "tsx": "chevron.left.forwardslash.chevron.right"
        case "py": "chevron.left.forwardslash.chevron.right"
        default: "doc.plaintext"
        }
    }

    private func fileColor(for ext: String) -> Color {
        switch ext.lowercased() {
        case "swift": .orange
        case "md", "txt": .blue
        case "json", "yaml", "yml", "toml": .purple
        case "js", "jsx", "ts", "tsx": .yellow
        case "py": .green
        default: NexusStyle.accent
        }
    }
}

struct FileEditorView: View {
    @EnvironmentObject private var workspace: WorkspaceStore
    let fileURL: URL
    @State private var text = ""
    @State private var originalText = ""
    @State private var status: String?

    private var isDirty: Bool { text != originalText }
    private var lineCount: Int { max(1, text.split(separator: "\n", omittingEmptySubsequences: false).count) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "doc.text")
                    .foregroundStyle(NexusStyle.accent)
                    .frame(width: 34, height: 34)
                    .background(NexusStyle.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 2) {
                    Text(fileURL.lastPathComponent).font(.subheadline.weight(.semibold)).lineLimit(1).truncationMode(.middle)
                    Text(workspace.projectURL?.lastPathComponent ?? "Project")
                        .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 8)
                if isDirty {
                    Circle().fill(.orange).frame(width: 7, height: 7)
                    Text("Edited").font(.caption2.weight(.medium)).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(NexusStyle.card)

            Divider()

            TextEditor(text: $text)
                .font(.system(size: 14, weight: .regular, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(.horizontal, 9)
                .padding(.top, 7)
                .background(NexusStyle.canvas)
                .accessibilityLabel("Code editor")

            HStack(spacing: 14) {
                Label("UTF-8", systemImage: "textformat")
                Text("\(lineCount) lines")
                Spacer()
                if let status { Text(status).lineLimit(1).truncationMode(.tail) }
                Text(fileURL.pathExtension.uppercased().isEmpty ? "TEXT" : fileURL.pathExtension.uppercased())
                    .fontWeight(.bold)
            }
            .font(.system(size: 10, weight: .medium, design: .monospaced))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background(NexusStyle.card)
        }
        .background(NexusStyle.canvas.ignoresSafeArea())
        .navigationTitle(fileURL.lastPathComponent)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    do {
                        try workspace.save(text, to: fileURL)
                        originalText = text
                        status = "Saved"
                    } catch { status = error.localizedDescription }
                } label: {
                    Text("Save").fontWeight(.semibold)
                }
                .disabled(!isDirty)
            }
        }
        .task {
            do {
                text = try workspace.read(fileURL)
                originalText = text
                status = "Ready"
            } catch { status = error.localizedDescription }
        }
    }
}

private struct ChatMessage: Identifiable {
    enum Role: String { case user, assistant }
    let id = UUID()
    let role: Role
    var text: String
}

struct ChatView: View {
    @State private var messages: [ChatMessage] = []
    @State private var draft = ""
    @State private var sending = false
    @State private var error: String?
    @FocusState private var composerFocused: Bool

    private let suggestions = ["Explain a Swift concept", "Help debug an error", "Write a small function"]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 9) {
                    Image(systemName: "sparkles").foregroundStyle(NexusStyle.accent)
                    Text(UserDefaults.standard.string(forKey: "provider.model") ?? "Choose a model")
                        .font(.caption.weight(.semibold)).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                    Circle().fill((try? KeychainStore.load(account: "custom-provider")) == nil ? Color.orange : Color.green)
                        .frame(width: 7, height: 7)
                    Text((try? KeychainStore.load(account: "custom-provider")) == nil ? "Setup needed" : "Ready")
                        .font(.caption2.weight(.medium)).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(NexusStyle.card)

                GeometryReader { geometry in
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 15) {
                                if messages.isEmpty {
                                    emptyChat
                                        .frame(maxWidth: .infinity, minHeight: max(280, geometry.size.height * 0.68), alignment: .center)
                                }
                                ForEach(messages) { message in
                                    messageRow(message, availableWidth: geometry.size.width)
                                        .id(message.id)
                                }
                                if sending {
                                    HStack(spacing: 8) {
                                        ProgressView().controlSize(.small)
                                        Text("Thinking…").font(.caption).foregroundStyle(.secondary)
                                        Spacer()
                                    }
                                }
                            }
                            .padding(.horizontal, 15).padding(.vertical, 17)
                        }
                        .scrollIndicators(.hidden)
                        .scrollDismissesKeyboard(.interactively)
                        .onChange(of: messages.count) { _, _ in scrollToLatest(proxy) }
                        .onChange(of: messages.last?.text) { _, _ in scrollToLatest(proxy) }
                    }
                }

                if let error {
                    Text(error).font(.caption).foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16).padding(.bottom, 6)
                }

                composer
            }
            .background(NexusStyle.canvas.ignoresSafeArea())
            .navigationTitle("Assistant")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) {
                Button("New") { messages.removeAll(); error = nil; draft = "" }
                    .font(.subheadline.weight(.semibold))
                    .disabled(messages.isEmpty || sending)
            } }
        }
    }

    private var emptyChat: some View {
        VStack(spacing: 16) {
            Image(systemName: "sparkles")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(NexusStyle.accent)
                .frame(width: 58, height: 58)
                .background(NexusStyle.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 19))
            VStack(spacing: 6) {
                Text("What are you building?")
                    .font(.system(size: 22, weight: .bold, design: .rounded)).tracking(-0.3)
                Text("Ask a coding question or start with an idea.")
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            VStack(spacing: 8) {
                ForEach(suggestions, id: \.self) { suggestion in
                    Button {
                        draft = suggestion
                        composerFocused = true
                    } label: {
                        HStack {
                            Text(suggestion).font(.subheadline).foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: "arrow.up.left").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 13).frame(height: 42)
                        .background(NexusStyle.card, in: RoundedRectangle(cornerRadius: 13))
                        .overlay(RoundedRectangle(cornerRadius: 13).stroke(NexusStyle.separator, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: 330)
        }
        .padding(.horizontal, 8)
    }

    private func messageRow(_ message: ChatMessage, availableWidth: CGFloat) -> some View {
        HStack(alignment: .top, spacing: 9) {
            if message.role == .user { Spacer(minLength: 28) }
            if message.role == .assistant {
                Image(systemName: "sparkles")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(NexusStyle.accent)
                    .frame(width: 27, height: 27)
                    .background(NexusStyle.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 9))
            }
            Text(message.text.isEmpty ? " " : message.text)
                .font(.system(size: 15))
                .textSelection(.enabled)
                .padding(.horizontal, 14).padding(.vertical, 11)
                .frame(maxWidth: min(availableWidth * 0.84, 520), alignment: .leading)
                .background(message.role == .user ? NexusStyle.accent.opacity(0.14) : NexusStyle.card,
                            in: RoundedRectangle(cornerRadius: 17))
                .overlay(RoundedRectangle(cornerRadius: 17).stroke(NexusStyle.separator, lineWidth: 1))
            if message.role == .assistant { Spacer(minLength: 18) }
        }
        .frame(maxWidth: .infinity)
    }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("Message NEXUS…", text: $draft, axis: .vertical)
                .font(.system(size: 15))
                .lineLimit(1...5)
                .focused($composerFocused)
                .textInputAutocapitalization(.sentences)
                .padding(.horizontal, 14).padding(.vertical, 12)
                .background(NexusStyle.card, in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(NexusStyle.separator, lineWidth: 1))
                .accessibilityLabel("Message")
            Button { Task { await send() } } label: {
                Group {
                    if sending { ProgressView().tint(.white) }
                    else { Image(systemName: "arrow.up").font(.system(size: 16, weight: .bold)) }
                }
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .background(NexusStyle.accent, in: RoundedRectangle(cornerRadius: 15))
            }
            .disabled(sending || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityLabel("Send message")
        }
        .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 9)
        .background(NexusStyle.canvas)
    }

    private func scrollToLatest(_ proxy: ScrollViewProxy) {
        guard let last = messages.last else { return }
        withAnimation(.easeOut(duration: 0.18)) { proxy.scrollTo(last.id, anchor: .bottom) }
    }

    @MainActor
    private func send() async {
        let prompt = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty, let key = try? KeychainStore.load(account: "custom-provider"), !key.isEmpty else {
            error = "Add an API key in Provider settings to start chatting."
            return
        }
        let base = UserDefaults.standard.string(forKey: "provider.baseURL") ?? "https://api.openai.com/v1"
        let model = UserDefaults.standard.string(forKey: "provider.model") ?? "gpt-4.1-mini"
        draft = ""
        error = nil
        composerFocused = false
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

struct ProviderView: View {
    @State private var baseURL = UserDefaults.standard.string(forKey: "provider.baseURL") ?? "https://api.openai.com/v1"
    @State private var model = UserDefaults.standard.string(forKey: "provider.model") ?? "gpt-4.1-mini"
    @State private var apiKey = ""
    @State private var message = ""
    @State private var checking = false
    @State private var hasSavedKey = false

    var body: some View {
        NavigationStack {
            PageColumn {
                VStack(alignment: .leading, spacing: 7) {
                    Eyebrow(title: "Connection")
                    Text("Bring your own model")
                        .font(.system(size: 27, weight: .bold, design: .rounded)).tracking(-0.4)
                    Text("Connect an OpenAI-compatible API endpoint. Your key is stored in iOS Keychain.")
                        .font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Label("API ENDPOINT", systemImage: "point.3.connected.trianglepath.dotted")
                            .font(.system(size: 11, weight: .bold, design: .rounded)).tracking(0.8)
                            .foregroundStyle(NexusStyle.accent)
                        Spacer()
                        if hasSavedKey {
                            Label("Key saved", systemImage: "checkmark.shield.fill")
                                .font(.caption2.weight(.medium)).foregroundStyle(.green)
                        }
                    }

                    inputField(label: "Base URL", placeholder: "https://api.example.com/v1", text: $baseURL)
                    inputField(label: "Model ID", placeholder: "model-name", text: $model)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("API KEY").font(.system(size: 10, weight: .bold, design: .rounded)).tracking(0.8).foregroundStyle(.secondary)
                        SecureField(hasSavedKey ? "Saved securely · enter to replace" : "Paste API key", text: $apiKey)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .padding(.horizontal, 13).frame(height: 46)
                            .background(NexusStyle.canvas, in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(NexusStyle.separator, lineWidth: 1))
                    }

                    Button { saveConnection() } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "lock.fill")
                            Text("Save connection")
                            Spacer()
                            Image(systemName: "arrow.right").font(.caption.weight(.bold))
                        }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 14).frame(height: 47)
                        .background(NexusStyle.accent, in: RoundedRectangle(cornerRadius: 13))
                    }
                }
                .padding(17)
                .background(NexusStyle.card, in: RoundedRectangle(cornerRadius: 21))
                .overlay(RoundedRectangle(cornerRadius: 21).stroke(NexusStyle.separator, lineWidth: 1))

                Button { Task { await checkConnection() } } label: {
                    HStack(spacing: 9) {
                        if checking { ProgressView().controlSize(.small) }
                        else { Image(systemName: "bolt.horizontal.circle") }
                        Text(checking ? "Checking endpoint…" : "Test connection")
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(NexusStyle.accent)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(NexusStyle.accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 14))
                }
                .disabled(checking)

                if !message.isEmpty {
                    Label(message, systemImage: message.localizedCaseInsensitiveContains("failed") ? "exclamationmark.triangle" : "checkmark.circle")
                        .font(.caption).foregroundStyle(message.localizedCaseInsensitiveContains("failed") ? .red : .secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(13).background(NexusStyle.card, in: RoundedRectangle(cornerRadius: 13))
                }

                VStack(alignment: .leading, spacing: 10) {
                    Eyebrow(title: "Privacy")
                    Label("Credentials stay in Keychain", systemImage: "key.horizontal")
                    Label("Use provider API keys, not ChatGPT or Claude subscription passwords", systemImage: "checkmark.shield")
                }
                .font(.caption).foregroundStyle(.secondary)
                .padding(15).frame(maxWidth: .infinity, alignment: .leading)
                .background(NexusStyle.card, in: RoundedRectangle(cornerRadius: 16))

                if hasSavedKey {
                    Button(role: .destructive) {
                        do {
                            try KeychainStore.delete(account: "custom-provider")
                            hasSavedKey = false
                            apiKey = ""
                            message = "Saved API key removed from this iPhone."
                        } catch { message = error.localizedDescription }
                    } label: {
                        Label("Remove saved API key", systemImage: "trash")
                            .font(.caption.weight(.medium)).frame(maxWidth: .infinity, minHeight: 42)
                    }
                }
            }
            .navigationTitle("Provider")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .task { hasSavedKey = (try? KeychainStore.load(account: "custom-provider")) != nil }
        }
    }

    private func inputField(label: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label.uppercased()).font(.system(size: 10, weight: .bold, design: .rounded)).tracking(0.8).foregroundStyle(.secondary)
            TextField(placeholder, text: text)
                .keyboardType(label == "Base URL" ? .URL : .default)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .padding(.horizontal, 13).frame(height: 46)
                .background(NexusStyle.canvas, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(NexusStyle.separator, lineWidth: 1))
        }
    }

    private func saveConnection() {
        do {
            guard !apiKey.isEmpty || hasSavedKey else { throw ProviderError.missingCredential }
            if !apiKey.isEmpty {
                try KeychainStore.save(apiKey, account: "custom-provider")
                apiKey = ""
            }
            UserDefaults.standard.set(baseURL, forKey: "provider.baseURL")
            UserDefaults.standard.set(model, forKey: "provider.model")
            hasSavedKey = true
            message = "Connection saved on this iPhone."
        } catch { message = error.localizedDescription }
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
                apiKey = ""
                hasSavedKey = true
            } else if let stored = try KeychainStore.load(account: "custom-provider"), !stored.isEmpty {
                credential = stored
            } else {
                throw ProviderError.missingCredential
            }
            UserDefaults.standard.set(baseURL, forKey: "provider.baseURL")
            UserDefaults.standard.set(model, forKey: "provider.model")
            let count = try await OpenAICompatibleProvider(baseURL: baseURL, apiKey: credential).availableModelCount()
            message = "Connected · \(count) models reported by the endpoint"
        } catch { message = "Connection failed: \(error.localizedDescription)" }
    }
}
