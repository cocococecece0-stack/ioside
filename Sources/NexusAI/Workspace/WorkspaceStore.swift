import Foundation
import Combine

struct FileSnapshot: Identifiable {
    let id = UUID()
    let relativePath: String
    let previousData: Data? // nil = file did not exist before the change
    let timestamp: Date
}

@MainActor
final class WorkspaceStore: ObservableObject {
    @Published private(set) var projectURL: URL?
    @Published private(set) var files: [URL] = []
    @Published private(set) var isImporting = false
    @Published var errorMessage: String?
    @Published var openFiles: [URL] = []
    /// Name of the original folder picked in Files (restored from bookmark metadata).
    @Published private(set) var sourceFolderName: String?
    @Published private(set) var isExternalPhoneFolder: Bool = false
    @Published private(set) var folderDisplayName: String = "SandboxProject"
    @Published var statusBanner: String?
    @Published private(set) var snapshots: [FileSnapshot] = []

    private var scopedRootURL: URL?
    private let externalBookmarkKey = "nexus.externalFolderBookmark"

    private let root = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    private let defaults = UserDefaults.standard

    init() {
        if !restoreExternalFolder() {
            restoreLastProject()
        }
        ensureActiveProject()
    }

    /// Restores direct access to a phone folder picked in a previous launch.
    @discardableResult
    private func restoreExternalFolder() -> Bool {
        guard let data = defaults.data(forKey: externalBookmarkKey) else { return false }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale),
              FileManager.default.fileExists(atPath: url.path) else {
            defaults.removeObject(forKey: externalBookmarkKey)
            return false
        }
        if stale, let fresh = try? url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil) {
            defaults.set(fresh, forKey: externalBookmarkKey)
        }
        if url.startAccessingSecurityScopedResource() {
            scopedRootURL = url
        }
        projectURL = url
        isExternalPhoneFolder = true
        folderDisplayName = url.lastPathComponent
        sourceFolderName = url.lastPathComponent
        files = Self.listFiles(in: url)
        return true
    }

    private func releaseScopedAccess() {
        if let scoped = scopedRootURL {
            scoped.stopAccessingSecurityScopedResource()
            scopedRootURL = nil
        }
    }

    /// Opens a real folder from the phone (Files/iCloud) as the active
    /// project root. The folder is used in place; access is kept for the
    /// whole session and restored after relaunch via a saved bookmark.
    func attachPhoneFolder(from pickedURL: URL) {
        releaseScopedAccess()
        if (try? pickedURL.resourceValues(forKeys: [.isUbiquitousItemKey]))?.isUbiquitousItem == true {
            _ = try? FileManager.default.startDownloadingUbiquitousItem(at: pickedURL)
        }
        if pickedURL.startAccessingSecurityScopedResource() {
            scopedRootURL = pickedURL
        }
        do {
            let bookmark = try pickedURL.bookmarkData(options: .minimalBookmark,
                                                      includingResourceValuesForKeys: nil,
                                                      relativeTo: nil)
            defaults.set(bookmark, forKey: externalBookmarkKey)
            defaults.set(pickedURL.lastPathComponent, forKey: "nexus.projectSourceName")
        } catch {
            statusBanner = "Папка открыта на эту сессию (bookmark не сохранился: \(error.localizedDescription))"
        }
        projectURL = pickedURL
        isExternalPhoneFolder = true
        folderDisplayName = pickedURL.lastPathComponent
        sourceFolderName = pickedURL.lastPathComponent
        files = Self.listFiles(in: pickedURL)
        statusBanner = "Открыта папка с iPhone: \(pickedURL.lastPathComponent)"
    }

    /// Returns to the built-in sandbox project (Documents/Projects/SandboxProject).
    func switchToLocalSandbox() {
        releaseScopedAccess()
        defaults.removeObject(forKey: externalBookmarkKey)
        isExternalPhoneFolder = false
        projectURL = nil
        defaults.removeObject(forKey: "nexus.projectName")
        ensureActiveProject()
        folderDisplayName = projectURL?.lastPathComponent ?? "SandboxProject"
    }

    @discardableResult
    func rollbackLastChange() -> String {
        guard let last = snapshots.popLast() else {
            return "Нет сохранённых снапшотов для отката"
        }
        guard let root = projectURL else { return "Проект не открыт" }
        let target = root.appendingPathComponent(last.relativePath)
        do {
            if let previousData = last.previousData {
                try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                try previousData.write(to: target, options: .atomic)
                refresh()
                return "Откат выполнен: восстановлен \(last.relativePath)"
            }
            if FileManager.default.fileExists(atPath: target.path) {
                try FileManager.default.removeItem(at: target)
            }
            refresh()
            return "Откат выполнен: удалён созданный файл \(last.relativePath)"
        } catch {
            return "Откат не удался: \(error.localizedDescription)"
        }
    }

    private func captureSnapshot(for url: URL) {
        let previous = try? Data(contentsOf: url)
        if let previous, previous.count > 2_000_000 { return }
        snapshots.append(FileSnapshot(relativePath: relativePath(url), previousData: previous, timestamp: Date()))
        if snapshots.count > 50 { snapshots.removeFirst(snapshots.count - 50) }
    }

    /// Guarantees an active local project always exists, so file/folder
    /// creation never fails with "no project open" on a fresh install.
    func ensureActiveProject() {
        if projectURL != nil { return }
        let name = "SandboxProject"
        let destination = root.appendingPathComponent("Projects", isDirectory: true)
            .appendingPathComponent(name, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
            let readme = destination.appendingPathComponent("README.md")
            if !FileManager.default.fileExists(atPath: readme.path) {
                try "# SandboxProject\n\nЛокальный проект в IIde.\n\nСоздавайте файлы кнопкой «+» или импортируйте папку из «Файлов».\n"
                    .write(to: readme, atomically: true, encoding: .utf8)
            }
            projectURL = destination
            folderDisplayName = name
            isExternalPhoneFolder = false
            files = Self.listFiles(in: destination)
            defaults.set(name, forKey: "nexus.projectName")
        } catch {
            errorMessage = "Не удалось создать локальный проект: \(error.localizedDescription)"
        }
    }

    /// Restores the working copy saved inside the app container, so the
    /// project is still open after an app relaunch.
    private func restoreLastProject() {
        sourceFolderName = defaults.string(forKey: "nexus.projectSourceName")
        guard let name = defaults.string(forKey: "nexus.projectName"), !name.isEmpty else { return }
        let candidate = root.appendingPathComponent("Projects", isDirectory: true)
            .appendingPathComponent(name, isDirectory: true)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: candidate.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            defaults.removeObject(forKey: "nexus.projectName")
            return
        }
        projectURL = candidate
        folderDisplayName = candidate.lastPathComponent
        files = Self.listFiles(in: candidate)
    }

    /// Resolves the saved security-scoped bookmark of the original folder.
    /// Callers must wrap the returned URL in
    /// startAccessingSecurityScopedResource()/stop... while using it.
    func resolvedSourceFolderURL() -> URL? {
        guard let data = defaults.data(forKey: "nexus.projectBookmark") else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale) else {
            return nil
        }
        if stale { defaults.removeObject(forKey: "nexus.projectBookmark") }
        return url
    }

    func importFolder(from source: URL) {
        guard !isImporting else { return }
        isImporting = true
        errorMessage = nil
        // Persist a security-scoped bookmark while the picker URL is valid,
        // so the original folder can be resolved again in later launches.
        let accessing = source.startAccessingSecurityScopedResource()
        if let bookmark = try? source.bookmarkData(options: .minimalBookmark,
                                                    includingResourceValuesForKeys: nil,
                                                    relativeTo: nil) {
            defaults.set(bookmark, forKey: "nexus.projectBookmark")
            defaults.set(source.lastPathComponent, forKey: "nexus.projectSourceName")
            sourceFolderName = source.lastPathComponent
        }
        if accessing { source.stopAccessingSecurityScopedResource() }
        let projects = root.appendingPathComponent("Projects", isDirectory: true)
        let destination = projects.appendingPathComponent(source.lastPathComponent, isDirectory: true)
        let staging = projects.appendingPathComponent(".import-\(UUID().uuidString)", isDirectory: true)

        Task.detached(priority: .userInitiated) { [weak self] in
            do {
                try Self.copyFolder(source, to: staging, finalDestination: destination)
                await self?.finishImport(projectURL: destination, files: Self.listFiles(in: destination))
            } catch {
                await self?.failImport("Импорт не удался: \(error.localizedDescription)")
            }
        }
    }

    /// Direct children of a directory inside the project (folders first).
    func entries(in directory: URL) -> [URL] {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
        return urls.sorted { a, b in
            let aDir = (try? a.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            let bDir = (try? b.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if aDir != bDir { return aDir }
            return a.lastPathComponent.localizedCaseInsensitiveCompare(b.lastPathComponent) == .orderedAscending
        }
    }

    func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? url.hasDirectoryPath
    }

    /// Recursively copies a picked folder into `directory` inside the active
    /// project. Existing destination files are overwritten (merge import).
    func importFolderIntoCurrent(_ source: URL, into directory: URL) {
        ensureActiveProject()
        let accessing = source.startAccessingSecurityScopedResource()
        defer { if accessing { source.stopAccessingSecurityScopedResource() } }
        do {
            let destination = directory.appendingPathComponent(source.lastPathComponent, isDirectory: true)
            try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
            guard let enumerator = FileManager.default.enumerator(
                at: source, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else {
                refresh()
                return
            }
            let sourcePrefix = source.standardizedFileURL.path + "/"
            while let item = enumerator.nextObject() as? URL {
                let relative = item.standardizedFileURL.path.replacingOccurrences(of: sourcePrefix, with: "")
                let target = destination.appendingPathComponent(relative)
                if isDirectory(item) {
                    try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
                } else {
                    try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                    if FileManager.default.fileExists(atPath: target.path) {
                        try FileManager.default.removeItem(at: target)
                    }
                    try FileManager.default.copyItem(at: item, to: target)
                }
            }
            refresh()
        } catch {
            errorMessage = "Импорт папки не удался: \(error.localizedDescription)"
        }
    }

    /// Copies picked files into `directory` inside the active project.
    func importFiles(_ sources: [URL], into directory: URL) {
        ensureActiveProject()
        for source in sources {
            let accessing = source.startAccessingSecurityScopedResource()
            defer { if accessing { source.stopAccessingSecurityScopedResource() } }
            do {
                let target = directory.appendingPathComponent(source.lastPathComponent)
                if FileManager.default.fileExists(atPath: target.path) {
                    try FileManager.default.removeItem(at: target)
                }
                try FileManager.default.copyItem(at: source, to: target)
            } catch {
                errorMessage = "Не удалось импортировать \(source.lastPathComponent): \(error.localizedDescription)"
            }
        }
        refresh()
    }

    func refresh() {
        guard let projectURL else { files = []; return }
        files = Self.listFiles(in: projectURL)
    }

    func read(_ url: URL) throws -> String {
        try validate(url)
        let values = try url.resourceValues(forKeys: [.fileSizeKey])
        guard (values.fileSize ?? 0) <= 5_000_000 else { throw WorkspaceError.fileTooLarge }
        return try String(contentsOf: url, encoding: .utf8)
    }

    func save(_ text: String, to url: URL) throws {
        try validate(url)
        captureSnapshot(for: url)
        try Data(text.utf8).write(to: url, options: .atomic)
        refresh()
    }

    func createFile(named name: String, in folder: URL? = nil) throws -> URL {
        ensureActiveProject()
        guard let projectURL else { throw WorkspaceError.noProject }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("/") else { throw WorkspaceError.invalidName }
        let parent = folder ?? projectURL
        try validateDirectory(parent)
        let url = parent.appendingPathComponent(trimmed)
        guard !FileManager.default.fileExists(atPath: url.path) else { throw WorkspaceError.alreadyExists }
        let starter = LanguageRegistry.detect(forFileName: trimmed)?.starterSnippet ?? ""
        try Data(starter.utf8).write(to: url, options: .atomic)
        refresh()
        return url
    }

    func createFolder(named name: String, in folder: URL? = nil) throws -> URL {
        ensureActiveProject()
        guard let projectURL else { throw WorkspaceError.noProject }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("/") else { throw WorkspaceError.invalidName }
        let parent = folder ?? projectURL
        try validateDirectory(parent)
        let url = parent.appendingPathComponent(trimmed, isDirectory: true)
        guard !FileManager.default.fileExists(atPath: url.path) else { throw WorkspaceError.alreadyExists }
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        refresh()
        return url
    }

    func rename(_ url: URL, to newName: String) throws {
        try validate(url)
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("/") else { throw WorkspaceError.invalidName }
        let destination = url.deletingLastPathComponent().appendingPathComponent(trimmed, isDirectory: url.hasDirectoryPath)
        guard !FileManager.default.fileExists(atPath: destination.path) else { throw WorkspaceError.alreadyExists }
        try FileManager.default.moveItem(at: url, to: destination)
        openFiles = openFiles.map { $0 == url ? destination : $0 }
        refresh()
    }

    func delete(_ url: URL) throws {
        try validate(url)
        captureSnapshot(for: url)
        try FileManager.default.removeItem(at: url)
        openFiles.removeAll { $0 == url }
        refresh()
    }

    func relativePath(_ url: URL) -> String {
        guard let projectURL else { return url.lastPathComponent }
        let prefix = projectURL.standardizedFileURL.path + "/"
        return url.standardizedFileURL.path.hasPrefix(prefix)
            ? String(url.standardizedFileURL.path.dropFirst(prefix.count))
            : url.lastPathComponent
    }

    struct SearchHit: Identifiable, Hashable {
        var id: String { "\(url.path):\(line)" }
        let url: URL
        let line: Int
        let text: String
    }

    /// Content search with a hard cap so a large project cannot freeze the UI.
    func search(_ query: String) -> [SearchHit] {
        guard !query.isEmpty else { return [] }
        var hits: [SearchHit] = []
        for file in files.prefix(400) {
            guard let content = try? read(file) else { continue }
            for (index, rawLine) in content.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
                let line = String(rawLine)
                if line.localizedCaseInsensitiveContains(query) {
                    hits.append(SearchHit(url: file, line: index + 1, text: String(line.prefix(240))))
                }
                if hits.count >= 200 { return hits }
            }
        }
        return hits
    }

    private func validate(_ url: URL) throws {
        guard let projectURL else { throw WorkspaceError.noProject }
        let rootPath = projectURL.resolvingSymlinksInPath().standardizedFileURL.path
        let candidatePath = url.resolvingSymlinksInPath().standardizedFileURL.path
        guard candidatePath.hasPrefix(rootPath + "/"), !url.lastPathComponent.isEmpty else {
            throw WorkspaceError.pathOutsideProject
        }
    }

    private func validateDirectory(_ url: URL) throws {
        guard let projectURL else { throw WorkspaceError.noProject }
        let rootPath = projectURL.resolvingSymlinksInPath().standardizedFileURL.path
        let candidatePath = url.resolvingSymlinksInPath().standardizedFileURL.path
        guard candidatePath == rootPath || candidatePath.hasPrefix(rootPath + "/") else {
            throw WorkspaceError.pathOutsideProject
        }
    }

    private func finishImport(projectURL: URL, files: [URL]) {
        self.projectURL = projectURL
        self.folderDisplayName = projectURL.lastPathComponent
        self.isExternalPhoneFolder = false
        self.files = files
        self.openFiles = []
        self.isImporting = false
        defaults.set(projectURL.lastPathComponent, forKey: "nexus.projectName")
    }

    private func failImport(_ message: String) {
        errorMessage = message
        isImporting = false
    }

    nonisolated private static func copyFolder(_ source: URL, to staging: URL, finalDestination: URL) throws {
        let hasAccess = source.startAccessingSecurityScopedResource()
        defer { if hasAccess { source.stopAccessingSecurityScopedResource() } }
        try FileManager.default.createDirectory(at: staging.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard !FileManager.default.fileExists(atPath: finalDestination.path) else { throw WorkspaceError.projectAlreadyExists }
        try FileManager.default.copyItem(at: source, to: staging)
        do {
            try FileManager.default.moveItem(at: staging, to: finalDestination)
        } catch {
            try? FileManager.default.removeItem(at: staging)
            throw error
        }
    }

    nonisolated private static func listFiles(in directory: URL) -> [URL] {
        guard let enumerator = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return [] }
        return enumerator.compactMap { $0 as? URL }
            .filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }
            .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }
}

enum WorkspaceError: LocalizedError {
    case noProject, pathOutsideProject, fileTooLarge, projectAlreadyExists, invalidName, alreadyExists

    var errorDescription: String? {
        switch self {
        case .noProject: "Проект не открыт."
        case .pathOutsideProject: "Файл находится вне выбранного проекта."
        case .fileTooLarge: "Файлы больше 5 МБ не открываются в редакторе."
        case .projectAlreadyExists: "Проект с таким именем уже есть. Переименуйте папку и повторите импорт."
        case .invalidName: "Недопустимое имя: используйте имя без символа «/»."
        case .alreadyExists: "Файл или папка с таким именем уже существует."
        }
    }
}
