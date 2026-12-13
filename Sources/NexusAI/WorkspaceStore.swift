import Foundation
import Combine

@MainActor
final class WorkspaceStore: ObservableObject {
    @Published private(set) var projectURL: URL?
    @Published private(set) var files: [URL] = []
    @Published private(set) var isImporting = false
    @Published var errorMessage: String?

    private let root = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]

    func importFolder(from source: URL) {
        guard !isImporting else { return }
        isImporting = true
        errorMessage = nil
        let projects = root.appendingPathComponent("Projects", isDirectory: true)
        let destination = projects.appendingPathComponent(source.lastPathComponent, isDirectory: true)
        let staging = projects.appendingPathComponent(".import-\(UUID().uuidString)", isDirectory: true)

        Task.detached(priority: .userInitiated) { [weak self] in
            do {
                try Self.copyFolder(source, to: staging, finalDestination: destination)
                let importedFiles = Self.listFiles(in: destination)
                await self?.finishImport(projectURL: destination, files: importedFiles)
            } catch {
                await self?.failImport("Import failed: \(error.localizedDescription)")
            }
        }
    }

    func refresh() {
        guard let projectURL else { files = []; return }
        files = Self.listFiles(in: projectURL)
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

    private func finishImport(projectURL: URL, files: [URL]) {
        self.projectURL = projectURL
        self.files = files
        isImporting = false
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
