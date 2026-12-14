import SwiftUI
import UIKit

struct WorkspaceView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var scheme
    @State private var importing = false
    @State private var importingFiles = false
    @State private var directAttachMode = false
    @State private var currentFolder: URL?
    @State private var refreshToken = 0
    @State private var search = ""
    @State private var searchHits: [WorkspaceStore.SearchHit] = []
    @State private var newItemName = ""
    @State private var newItemIsFolder = false
    @State private var showNewItem = false
    @State private var renamingURL: URL?
    @State private var renameText = ""
    @State private var deleteURL: URL?

    private var currentDirectory: URL {
        currentFolder ?? state.workspace.projectURL ?? URL(fileURLWithPath: NSHomeDirectory())
    }

    private var isSearching: Bool { !search.isEmpty }

    private var visibleFiles: [URL] {
        _ = refreshToken
        if isSearching {
            return state.workspace.files.filter { file in
                file.lastPathComponent.localizedCaseInsensitiveContains(search)
            }
        }
        return state.workspace.entries(in: currentDirectory)
    }

    private var pathSegments: [(title: String, url: URL?)] {
        guard let root = state.workspace.projectURL else { return [] }
        var segments: [(String, URL?)] = [(root.lastPathComponent, nil)]
        let relative = state.workspace.relativePath(currentDirectory)
        guard relative != root.lastPathComponent, !relative.isEmpty else { return segments }
        var accumulator = root
        for part in relative.split(separator: "/") {
            accumulator = accumulator.appendingPathComponent(String(part), isDirectory: true)
            segments.append((String(part), accumulator))
        }
        return segments
    }

    var body: some View {
        content
            .nexusBackground()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarItems }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result {
                if directAttachMode {
                    state.workspace.attachPhoneFolder(from: url)
                    currentFolder = nil
                    refreshToken += 1
                } else if state.workspace.projectURL != nil {
                    state.workspace.importFolderIntoCurrent(url, into: currentDirectory)
                    refreshToken += 1
                } else {
                    state.workspace.importFolder(from: url)
                }
            }
            directAttachMode = false
        }
        .fileImporter(isPresented: $importingFiles, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result {
                state.workspace.importFiles(urls, into: currentDirectory)
                refreshToken += 1
            }
        }
        .alert("Ошибка", isPresented: Binding(get: { state.workspace.errorMessage != nil },
                                             set: { if !$0 { state.workspace.errorMessage = nil } })) {
            Button(L10n.ok, role: .cancel) { state.workspace.errorMessage = nil }
        } message: { Text(state.workspace.errorMessage ?? "") }
        .sheet(isPresented: $showNewItem) { newItemSheet }
        .alert("Переименовать", isPresented: Binding(get: { renamingURL != nil }, set: { if !$0 { renamingURL = nil } })) {
            TextField("Имя", text: $renameText)
            Button(L10n.save) {
                if let url = renamingURL { try? state.workspace.rename(url, to: renameText) }
                renamingURL = nil
            }
            Button(L10n.cancel, role: .cancel) { renamingURL = nil }
        }
        .alert(L10n.confirmDelete, isPresented: Binding(get: { deleteURL != nil }, set: { if !$0 { deleteURL = nil } })) {
            Button(L10n.yesDelete, role: .destructive) {
                if let url = deleteURL {
                    if let current = currentFolder,
                       current.path == url.path || current.path.hasPrefix(url.path + "/") {
                        currentFolder = nil
                    }
                    try? state.workspace.delete(url)
                    refreshToken += 1
                }
                deleteURL = nil
            }
            Button(L10n.cancel, role: .cancel) { deleteURL = nil }
        }
    }

    private var title: String {
        state.workspace.projectURL?.lastPathComponent ?? L10n.projects
    }

    private var content: some View {
        Group {
            if state.workspace.projectURL == nil {
                emptyWorkspace
            } else {
                fileList
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbarItems: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button { showNewItem = true; newItemIsFolder = false } label: { Label(L10n.newFile, systemImage: "doc.badge.plus") }
                Button { showNewItem = true; newItemIsFolder = true } label: { Label(L10n.newFolder, systemImage: "folder.badge.plus") }
                Button { directAttachMode = true; importing = true } label: { Label("Открыть папку с iPhone напрямую", systemImage: "folder.badge.gearshape") }
                Button { importing = true } label: { Label("Импортировать папку сюда (копия)", systemImage: "square.and.arrow.down") }
                Button { importingFiles = true } label: { Label("Импортировать файлы", systemImage: "doc.on.doc") }
            } label: { Image(systemName: "plus").foregroundStyle(Theme.accent) }
        }
    }

    private var emptyWorkspace: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Image(systemName: "folder.badge.plus").font(.system(size: 30)).foregroundStyle(Theme.accent)
                    .frame(width: 64, height: 64).background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
                Text("Откройте свой проект").font(.system(size: 28, weight: .bold, design: .rounded))
                Text("Выберите папку в «Файлы». IIde создаст приватную копию на этом iPhone и позволит редактировать файлы.")
                    .font(.subheadline).foregroundStyle(Theme.muted(scheme)).fixedSize(horizontal: false, vertical: true)
                PrimaryButton(title: "Выбрать папку", icon: "folder", busy: state.workspace.isImporting) { importing = true }
                Text("Оригинальная папка не изменяется.")
                    .font(.caption).foregroundStyle(Theme.muted(scheme))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
        }
    }

    private var fileList: some View {
        ScrollView {
            VStack(spacing: 14) {
                breadcrumbs
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted(scheme))
                    TextField(L10n.searchFiles, text: $search)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    if !search.isEmpty { Button { search = "" } label: { Image(systemName: "xmark.circle.fill") } }
                }
                .padding(.horizontal, 13).frame(height: 46)
                .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 13))
                .overlay(RoundedRectangle(cornerRadius: 13).stroke(Theme.border(scheme), lineWidth: 1))

                HStack {
                    SectionTitle(title: "\(L10n.files) · \(visibleFiles.count)")
                    Spacer()
                    Button { Task { searchHits = state.workspace.search(search) } } label: {
                        Text(L10n.searchCode).font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                    }.disabled(search.isEmpty)
                }

                if !searchHits.isEmpty {
                    Panel {
                        SectionTitle(title: "Совпадения")
                        ForEach(searchHits) { hit in
                            NavigationLink { FileEditorView(fileURL: hit.url, initialLine: hit.line) } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(state.workspace.relativePath(hit.url)):\(hit.line)")
                                        .font(.caption.monospaced()).foregroundStyle(Theme.accent)
                                    Text(hit.text).font(.caption).lineLimit(2).foregroundStyle(Theme.muted(scheme))
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                            .padding(.vertical, 5)
                        }
                    }
                }

                LazyVStack(spacing: 0) {
                    ForEach(visibleFiles, id: \.self) { url in
                        rowContent(url)
                            .contextMenu {
                                if state.workspace.isDirectory(url) {
                                    Button { currentFolder = url; refreshToken += 1 } label: { Label("Открыть папку", systemImage: "folder") }
                                }
                                ShareLink(item: url) { Label("Поделиться", systemImage: "square.and.arrow.up") }
                                Button { renamingURL = url; renameText = url.lastPathComponent } label: { Label(L10n.rename, systemImage: "pencil") }
                                Button(role: .destructive) { deleteURL = url } label: { Label(L10n.delete, systemImage: "trash") }
                            }
                        Divider().background(Theme.border(scheme)).padding(.leading, 56)
                    }
                }
                .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.border(scheme), lineWidth: 1))
            }
            .padding(16)
        }
        .scrollIndicators(.hidden)
    }

    private var breadcrumbs: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 4) {
                ForEach(pathSegments.indices, id: \.self) { index in
                    let segment = pathSegments[index]
                    Button {
                        currentFolder = segment.url
                        refreshToken += 1
                    } label: {
                        Text(index == 0 ? segment.title : segment.title)
                            .font(.caption.weight(index == pathSegments.count - 1 ? .bold : .regular))
                            .foregroundStyle(index == pathSegments.count - 1 ? Theme.accent : Theme.muted(scheme))
                            .lineLimit(1)
                    }
                    .buttonStyle(.plain)
                    if index < pathSegments.count - 1 {
                        Image(systemName: "chevron.right").font(.system(size: 8)).foregroundStyle(Theme.muted(scheme))
                    }
                }
                if currentFolder != nil {
                    Button {
                        currentFolder = (currentDirectory.deletingLastPathComponent().path == state.workspace.projectURL?.path)
                            ? nil : currentDirectory.deletingLastPathComponent()
                        refreshToken += 1
                    } label: {
                        Label("Вверх", systemImage: "arrow.up").font(.caption.weight(.semibold))
                    }
                    .padding(.leading, 8)
                }
            }
        }
        .scrollIndicators(.hidden)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func rowContent(_ url: URL) -> some View {
        if !isSearching, state.workspace.isDirectory(url) {
            Button {
                currentFolder = url
                refreshToken += 1
            } label: { fileRow(url) }
            .buttonStyle(.plain)
        } else {
            NavigationLink { FileEditorView(fileURL: url) } label: { fileRow(url) }
                .buttonStyle(.plain)
        }
    }

    private func fileRow(_ url: URL) -> some View {
        HStack(spacing: 11) {
            Image(systemName: state.workspace.isDirectory(url) ? "folder.fill" : icon(for: url.pathExtension)).font(.system(size: 14, weight: .semibold))
                .foregroundStyle(color(for: url.pathExtension))
                .frame(width: 34, height: 34).background(color(for: url.pathExtension).opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(url.lastPathComponent).font(.system(size: 13, weight: .medium, design: .monospaced))
                    .lineLimit(1).truncationMode(.middle)
                Text((state.workspace.relativePath(url) as NSString).deletingLastPathComponent)
                    .font(.caption2).foregroundStyle(Theme.muted(scheme)).lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.muted(scheme))
        }
        .padding(.horizontal, 11).padding(.vertical, 9)
        .contentShape(Rectangle())
    }

    private var newItemSheet: some View {
        NavigationStack {
            Form {
                TextField("Имя", text: $newItemName).autocapitalization(.none)
                Picker("Тип", selection: $newItemIsFolder) {
                    Text(L10n.newFile).tag(false)
                    Text(L10n.newFolder).tag(true)
                }
                .pickerStyle(.segmented)
                Button(L10n.create) {
                    do {
                        if newItemIsFolder { _ = try state.workspace.createFolder(named: newItemName, in: currentDirectory) }
                        else { _ = try state.workspace.createFile(named: newItemName, in: currentDirectory) }
                        refreshToken += 1
                        showNewItem = false
                        newItemName = ""
                    } catch { state.workspace.errorMessage = error.localizedDescription }
                }
            }
            .navigationTitle(newItemIsFolder ? L10n.newFolder : L10n.newFile)
            .toolbar { Button(L10n.cancel) { showNewItem = false } }
        }
        .presentationDetents([.medium])
    }

    private func icon(for ext: String) -> String {
        switch ext.lowercased() {
        case "swift": "swift"
        case "md", "txt": "doc.text"
        case "json", "yaml", "yml", "toml": "curlybraces"
        case "png", "jpg", "jpeg", "svg": "photo"
        case "js", "jsx", "ts", "tsx", "py", "rb", "go", "rs": "chevron.left.forwardslash.chevron.right"
        case "sh": "terminal"
        default: "doc.plaintext"
        }
    }

    private func color(for ext: String) -> Color {
        switch ext.lowercased() {
        case "swift": .orange
        case "md", "txt": .blue
        case "json", "yaml", "yml", "toml": .purple
        case "js", "jsx", "ts", "tsx": .yellow
        case "py": .green
        default: Theme.accent
        }
    }
}

// MARK: - Full screen editor

struct FileEditorView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var scheme
    let fileURL: URL
    var initialLine: Int? = nil

    @State private var text = ""
    @State private var original = ""
    @State private var status = ""
    @State private var showFind = false
    @State private var findText = ""
    @State private var replaceText = ""
    @State private var showPreview = false
    @FocusState private var editorFocused: Bool

    private var isDirty: Bool { text != original }
    private var lines: [String] { text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "doc.text").foregroundStyle(Theme.accent)
                    .frame(width: 30, height: 30).background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 1) {
                    Text(fileURL.lastPathComponent).font(.subheadline.weight(.semibold)).lineLimit(1).truncationMode(.middle)
                    Text(state.workspace.relativePath(fileURL)).font(.caption2).foregroundStyle(Theme.muted(scheme)).lineLimit(1)
                }
                Spacer(minLength: 0)
                if isDirty { StatusDot(active: false) }
                ShareLink(item: fileURL) {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel("Поделиться файлом")
                Button { showPreview.toggle() } label: { Image(systemName: showPreview ? "pencil" : "eye") }
                    .accessibilityLabel(showPreview ? "Редактирование" : "Предпросмотр с подсветкой")
                Button { showFind.toggle() } label: { Image(systemName: "magnifyingglass") }
            }
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background(Theme.surface(scheme))

            if showFind {
                VStack(spacing: 6) {
                    HStack {
                        TextField("Найти в файле", text: $findText).textInputAutocapitalization(.never)
                        Button("Найти") { findNext() }
                        Button { showFind = false } label: { Image(systemName: "xmark") }
                    }
                    HStack {
                        TextField("Заменить на", text: $replaceText).textInputAutocapitalization(.never)
                        Button("Заменить") { replaceFirst() }
                        Button("Все") { replaceAll() }
                    }
                }
                .font(.caption).padding(.horizontal, 14).padding(.vertical, 7)
                .background(Theme.surface2(scheme))
            }

            Divider().background(Theme.border(scheme))

            GeometryReader { geo in
                HStack(alignment: .top, spacing: 0) {
                    VStack(spacing: 0) {
                        ForEach(lines.indices, id: \.self) { index in
                            Text("\(index + 1)")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(Theme.muted(scheme).opacity(0.65))
                                .frame(width: 36, alignment: .trailing)
                                .padding(.vertical, 1)
                        }
                    }
                    .padding(.top, 8)
                    .background(Theme.surface2(scheme))

                    if showPreview {
                        if ["html", "htm"].contains(fileURL.pathExtension.lowercased()) {
                            HTMLRunnerView(
                                htmlFileURL: fileURL,
                                allowingReadAccessTo: state.workspace.projectURL,
                                onSendLogsToAgent: { logs in
                                    Task { @MainActor in
                                        await state.agent.start(
                                            task: logs + "\nФайл: \(state.workspace.relativePath(fileURL))",
                                            roles: [.developer],
                                            autoApprove: state.autoApproveTools)
                                    }
                                    status = "Логи отправлены агенту (вкладка «Чат», режим «Билд»)"
                                }
                            )
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(Theme.background(scheme))
                        } else {
                        HighlightedCodeView(text: text, spec: languageSpec)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Theme.background(scheme))
                        }
                    } else {
                        CodeTextEditor(text: $text)
                            .padding(.leading, 4)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Theme.background(scheme))
                            .accessibilityLabel("Редактор кода")
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }

            HStack(spacing: 12) {
                Text("UTF-8")
                Text("\(lines.count) строк")
                if !lintStats.warnings.isEmpty {
                    Text("\(lintStats.warnings.count) предупр.")
                        .foregroundStyle(Theme.orange)
                }
                if !status.isEmpty { Text(status).lineLimit(1) }
                Spacer()
                Text(languageSpec?.name ?? fileURL.pathExtension.uppercased()).fontWeight(.bold)
            }
            .font(.system(size: 10, weight: .medium, design: .monospaced))
            .foregroundStyle(Theme.muted(scheme))
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Theme.surface(scheme))
        }
        .nexusBackground()
        .navigationTitle(fileURL.lastPathComponent)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(L10n.save) {
                    do {
                        try state.workspace.save(text, to: fileURL)
                        original = text
                        status = L10n.saved
                    } catch { status = error.localizedDescription }
                }
                .fontWeight(.semibold).disabled(!isDirty)
            }
        }
        .task {
            do {
                text = try state.workspace.read(fileURL)
                original = text
                status = ""
                if let initialLine { await scrollTo(line: initialLine) }
            } catch { status = error.localizedDescription }
        }
    }

    private var languageSpec: LanguageSpec? {
        LanguageRegistry.detect(forFileURL: fileURL)
    }

    private var lintStats: LanguageRegistry.LintStats {
        LanguageRegistry.lint(text, spec: languageSpec)
    }

    private func replaceFirst() {
        guard !findText.isEmpty, let range = text.range(of: findText, options: .caseInsensitive) else {
            status = "Не найдено"
            return
        }
        text.replaceSubrange(range, with: replaceText)
        status = "Заменено первое вхождение"
    }

    private func replaceAll() {
        guard !findText.isEmpty else { return }
        let count = text.components(separatedBy: findText).count - 1
        text = text.replacingOccurrences(of: findText, with: replaceText, options: .caseInsensitive)
        status = count > 0 ? "Заменено вхождений: \(count)" : "Не найдено"
    }

    private func findNext() {
        guard !findText.isEmpty, let range = text.range(of: findText, options: .caseInsensitive) else { return }
        editorFocused = true
        status = "Найдено на строке \(text[..<range.lowerBound].filter { $0 == "\n" }.count + 1)"
    }

    private func scrollTo(line: Int) {
        status = "Переход к строке \(line)"
    }
}
