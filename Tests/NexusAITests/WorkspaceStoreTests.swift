import XCTest
@testable import NexusAI

final class WorkspaceStoreTests: XCTestCase {
    func testWorkspaceErrorDescriptionsAreSafe() {
        XCTAssertEqual(WorkspaceError.pathOutsideProject.errorDescription, "This file is outside the selected project.")
        XCTAssertNotNil(WorkspaceError.fileTooLarge.errorDescription)
    }

    func testProviderRequiresHTTPSExceptLoopback() {
        XCTAssertNotNil(OpenAICompatibleProvider.validatedBaseURL("https://api.example.com/v1"))
        XCTAssertNotNil(OpenAICompatibleProvider.validatedBaseURL("http://localhost:11434/v1"))
        XCTAssertNil(OpenAICompatibleProvider.validatedBaseURL("http://api.example.com/v1"))
        XCTAssertNil(OpenAICompatibleProvider.validatedBaseURL("file:///tmp/provider"))
        XCTAssertNil(OpenAICompatibleProvider.validatedBaseURL("https://user:password@api.example.com/v1"))
    }

    @MainActor
    func testWorkspaceReadsImportedFileAndRejectsOutsideWrite() throws {
        let manager = FileManager.default
        let source = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: source, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: source) }
        let sourceFile = source.appendingPathComponent("hello.txt")
        try Data("hello".utf8).write(to: sourceFile)

        let workspace = WorkspaceStore()
        workspace.importFolder(from: source)
        let importedRoot = try XCTUnwrap(workspace.projectURL)
        defer { try? manager.removeItem(at: importedRoot) }
        let importedFile = importedRoot.appendingPathComponent("hello.txt")
        XCTAssertEqual(try workspace.read(importedFile), "hello")
        XCTAssertThrowsError(try workspace.save("changed", to: sourceFile))
        XCTAssertEqual(try String(contentsOf: sourceFile, encoding: .utf8), "hello")
    }
}
