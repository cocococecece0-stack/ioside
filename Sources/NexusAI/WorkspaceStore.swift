import Foundation
import Combine

@MainActor
final class WorkspaceStore: ObservableObject {
    @Published private(set) var projectURL: URL?
    @Published private(set) var files: [URL] = []
    @Published var errorMessage: String?

    private let root = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]

    func importFolder(from source: URL) {
        let hasAccess = source.startAccessingSecurityScopedResource()
        defer { if hasAccess { source.stopAccessingSecurityScopedResource() } }
        do {
            let destination = root.appendingPathComponent("Projects", isDirectory: true).appendingPathComponent(source.lastPathComponent, isDirectory: true)
            try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            guard !FileManager.default.fileExists(atPath: destination.path) else { throw WorkspaceError.projectAlreadyExists }
            try FileManager.default.copyItem(at: source, to: destination)
            projectURL = destination
            refresh()
            errorMessage = nil
        } catch { errorMessage = "Import failed: \(error.localizedDescription)" }
    }

    func refresh() {
        guard let projectURL else { files = []; return }
        guard let enumerator = FileManager.default.enumerator(at: projectURL, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { files = []; return }
        files = enumerator.compactMap { $0 as? URL }.filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }

    func read(_ url: URL) throws -> String {
        try validate(url)
        let values = try url.resourceValues(forKeys: [.fileSizeKey])
        guard (values.fileSize ?? 0) <= 2_000_000 else { throw WorkspaceError.fileTooLarge }
        return try String(contentsOf: url, encoding: .utf8)
    }

    func save(_ text: String, to url: URL) throws {
        try validate(url)
        try Data(text.utf8).write(to: url, options: .atomic)
        refresh()
    }

    private func validate(_ url: URL) throws {
        guard let projectURL else { throw WorkspaceError.noProject }
        let rootPath = projectURL.resolvingSymlinksInPath().standardizedFileURL.path
        let candidatePath = url.resolvingSymlinksInPath().standardizedFileURL.path
        guard candidatePath.hasPrefix(rootPath + "/"), !url.lastPathComponent.isEmpty else { throw WorkspaceError.pathOutsideProject }
    }
}

enum WorkspaceError: LocalizedError {
    case noProject, pathOutsideProject, fileTooLarge, projectAlreadyExists
    var errorDescription: String? {
        switch self {
        case .noProject: "No project is open."
        case .pathOutsideProject: "This file is outside the selected project."
        case .fileTooLarge: "Files over 2 MB are not opened in the text editor."
        case .projectAlreadyExists: "A project with this name already exists in local storage. Rename it in Files and import again."
        }
    }
}
