import XCTest
@testable import NexusAI

final class WorkspaceStoreTests: XCTestCase {
    func testWorkspaceErrorDescriptionsAreRussian() {
        XCTAssertEqual(WorkspaceError.pathOutsideProject.errorDescription, "Файл находится вне выбранного проекта.")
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
    func testWorkspaceReadsImportedFileAndRejectsOutsideWrite() async throws {
        let manager = FileManager.default
        let source = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: source, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: source) }
        let sourceFile = source.appendingPathComponent("hello.txt")
        try Data("hello".utf8).write(to: sourceFile)

        let workspace = WorkspaceStore()
        workspace.importFolder(from: source)
        let deadline = Date().addingTimeInterval(10)
        while workspace.isImporting && Date() < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertFalse(workspace.isImporting)
        let importedRoot = try XCTUnwrap(workspace.projectURL)
        defer { try? manager.removeItem(at: importedRoot) }
        let importedFile = importedRoot.appendingPathComponent("hello.txt")
        XCTAssertEqual(try workspace.read(importedFile), "hello")
        XCTAssertThrowsError(try workspace.save("changed", to: sourceFile))
        XCTAssertEqual(try String(contentsOf: sourceFile, encoding: .utf8), "hello")
    }

    @MainActor
    func testCreateRenameDeleteAndContentSearch() async throws {
        let manager = FileManager.default
        let source = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: source, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: source) }
        try Data("let answer = 42\n".utf8).write(to: source.appendingPathComponent("main.swift"))

        let workspace = WorkspaceStore()
        workspace.importFolder(from: source)
        let deadline = Date().addingTimeInterval(10)
        while workspace.isImporting && Date() < deadline { try await Task.sleep(for: .milliseconds(50)) }
        let root = try XCTUnwrap(workspace.projectURL)
        defer { try? manager.removeItem(at: root) }

        let created = try workspace.createFile(named: "notes.md")
        XCTAssertEqual(created.lastPathComponent, "notes.md")
        try workspace.save("swift testing", to: created)
        XCTAssertEqual(workspace.search("answer").count, 1)
        try workspace.rename(created, to: "notes2.md")
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent("notes2.md").path))
        try workspace.delete(root.appendingPathComponent("notes2.md"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("notes2.md").path))
        XCTAssertThrowsError(try workspace.createFile(named: "../escape.swift"))
    }
}

final class AgentEngineTests: XCTestCase {
    func testExtractsBalancedJSONObject() {
        let text = "Ответ: {\"steps\":[{\"title\":\"Шаг\"}],\"final\":\"готово\"}end"
        let object = AgentJSON.extractObject(text)
        XCTAssertEqual(object, "{\"steps\":[{\"title\":\"Шаг\"}],\"final\":\"готово\"}")
    }

    func testParsesToolCall() {
        let text = "{\"tool\":{\"name\":\"write_file\",\"args\":{\"path\":\"a.txt\",\"text\":\"hi\"}},\"final\":\"ok\"}"
        let parsed = AgentJSON.parse(text)
        XCTAssertEqual(parsed.tool?.name, .writeFile)
        XCTAssertEqual(parsed.tool?.args["path"], "a.txt")
        XCTAssertEqual(parsed.final, "ok")
    }

    func testFallsBackToRawText() {
        let parsed = AgentJSON.parse("обычный ответ без JSON")
        XCTAssertEqual(parsed.final, "обычный ответ без JSON")
        XCTAssertNil(parsed.tool)
    }
}

@MainActor
final class ProviderStoreTests: XCTestCase {
    func testPresetsCoverRequestedProviders() {
        let ids = Set(ProviderPresets.all.map(\.id))
        for required in ["openai", "anthropic", "gemini", "deepseek", "qwen", "openrouter",
                         "together", "groq", "mistral", "xai", "cohere", "ollama", "lmstudio", "custom"] {
            XCTAssertTrue(ids.contains(required), "Missing preset: \(required)")
        }
    }

    func testRouterResolvesPrimaryThenFallback() {
        let store = ProviderStore()
        let first = ModelDescriptor(id: "a", providerID: "openai", name: "A", context: nil,
                                    supportsTools: true, supportsVision: false, supportsReasoning: false,
                                    supportsStreaming: true, inputCost: nil, outputCost: nil)
        let second = ModelDescriptor(id: "b", providerID: "openai", name: "B", context: nil,
                                     supportsTools: false, supportsVision: false, supportsReasoning: false,
                                     supportsStreaming: true, inputCost: nil, outputCost: nil)
        store.models = [first, second]
        let profile = RouterProfile(id: "t", name: "T", primary: "openai/a", fallback: "openai/b",
                                    complex: "", fast: "", code: "", analysis: "")
        XCTAssertEqual(store.resolve("openai/a", profile: profile)?.id, "a")
        XCTAssertEqual(store.resolve("missing", profile: profile)?.id, "a")
        store.profiles = [RouterProfile(id: "t", name: "T", primary: "", fallback: "openai/b",
                                        complex: "", fast: "", code: "", analysis: "")]
        XCTAssertEqual(store.resolve("missing")?.id, "b")
    }
}

final class BundledCatalogTests: XCTestCase {
    func testBundledProviderDecoding() throws {
        let json = """
        [{"id":"tokenfast","name":"Token Fast","npm":"@ai-sdk/openai-compatible",
          "baseURL":"https://tokenfast.click/v1","apiKeyEnv":"TOKENFAST_API_KEY","apiKey":"",
          "models":[{"id":"deepseek/deepseek-v4.1-flash-1017-uncensored","name":"DeepSeek","context":1000000,"output":128000}]}]
        """
        let decoded = try JSONDecoder().decode([BundledProvider].self, from: Data(json.utf8))
        XCTAssertEqual(decoded.count, 1)
        XCTAssertEqual(decoded.first?.id, "tokenfast")
        XCTAssertEqual(decoded.first?.models.first?.context, 1_000_000)
        XCTAssertEqual(decoded.first?.apiKey, "")
    }

    func testBundledPresetsIncludeOpenCodeRouters() {
        let ids = Set(ProviderPresets.all.map(\.id))
        for required in ["tokenfast", "kilo", "pollinations", "orcarouter", "ollama-cloud", "runcrate", "cheapllm", "nvidia"] {
            XCTAssertTrue(ids.contains(required), "Missing bundled preset: \(required)")
        }
    }
}

final class IideRegressionTests: XCTestCase {
    @MainActor
    func testWorkspaceAlwaysHasActiveProject() {
        let workspace = WorkspaceStore()
        XCTAssertNotNil(workspace.projectURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: workspace.projectURL!.path))
    }

    @MainActor
    func testCreateFileUsesLanguageStarterAndLint() throws {
        let workspace = WorkspaceStore()
        let url = try workspace.createFile(named: "iide-check-\(UUID().uuidString.prefix(6)).swift")
        defer { try? workspace.delete(url) }
        let content = try workspace.read(url)
        XCTAssertTrue(content.contains("Hello from IIde"))
        let stats = LanguageRegistry.lint("func broken( {\n", spec: LanguageRegistry.detect(forFileURL: url))
        XCTAssertFalse(stats.warnings.isEmpty)
    }

    func testLanguageRegistryCovers25Languages() {
        XCTAssertGreaterThanOrEqual(LanguageRegistry.all.count, 25)
        XCTAssertEqual(LanguageRegistry.detect(forFileName: "Dockerfile")?.id, "dockerfile")
        XCTAssertEqual(LanguageRegistry.detect(forFileName: "main.py")?.id, "python")
        XCTAssertEqual(LanguageRegistry.detect(forFileName: "App.tsx")?.id, "tsx")
    }

    func testOpenCodeImporterParsesProvidersAndSkipsEnvKeys() throws {
        let json = """
        {"provider": {
          "tokenfast": {"name": "Token Fast", "options": {"baseURL": "https://tokenfast.click/v1", "apiKey": "tc_test_123"},
                        "models": {"deepseek-x": {"name": "DeepSeek X", "limit": {"context": 1000000}}}},
          "kilo": {"name": "Kilo", "options": {"baseURL": "https://api.kilo.ai/api/gateway", "apiKey": "{env:KILO_API_KEY}"},
                   "models": {"free-1": {"name": "Free 1"}}}
        }}
        """
        let result = try OpenCodeImporter.importFromJSONText(json)
        XCTAssertEqual(result.providers.count, 2)
        XCTAssertEqual(result.keysByProviderID["tokenfast"], "tc_test_123")
        XCTAssertNil(result.keysByProviderID["kilo"])
        XCTAssertEqual(result.providers.first { $0.id == "tokenfast" }?.models.first?.contextLimit, 1_000_000)
    }
}

final class CLIEngineTests: XCTestCase {
    @MainActor
    func testLocalFileCommandsAndJS() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("iide-cli-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let cli = MultiEngineCLIRunner(projectRootProvider: { root })
        let write = await cli.run("write hello.txt Привет мир")
        XCTAssertFalse(write.isError, write.output)
        let cat = await cli.run("cat hello.txt")
        XCTAssertEqual(cat.output, "Привет мир")
        let grep = await cli.run("grep Привет")
        XCTAssertTrue(grep.output.contains("hello.txt:1"), grep.output)
        let ls = await cli.run("ls")
        XCTAssertTrue(ls.output.contains("hello.txt"), ls.output)
        let js = await cli.run("js [1,2,3].map(x => x * 10).join(',')")
        XCTAssertTrue(js.output.contains("10,20,30"), js.output)
        XCTAssertEqual(js.engine, "JS")
        let remote = await cli.run("remote pytest")
        XCTAssertTrue(remote.isError)
        XCTAssertTrue(cli.commandHistory.contains("ls"))
    }

    func testChatCodeParserSplitsFences() {
        let text = "Готово:\n```swift\nprint(1)\n```\nИ ещё:\n```lua\nprint('hi')\n```"
        let segments = ChatCodeParser.parse(text)
        XCTAssertEqual(segments.count, 4)
        XCTAssertEqual(segments[1], .code(language: "swift", code: "print(1)"))
        XCTAssertEqual(segments[3], .code(language: "lua", code: "print('hi')"))
        let streaming = ChatCodeParser.parse("Текст\n```python\nx = 1")
        XCTAssertEqual(streaming.last, .code(language: "python", code: "x = 1"))
    }

    func testHighlightedCodePreservesTextAndDiffIsSane() {
        let source = "// комментарий\nfunc main() { print(\"hi\") } // хвост"
        let spec = LanguageRegistry.detect(forFileName: "main.swift")
        let attributed = HighlightedCode.attributed(text: source, spec: spec)
        XCTAssertEqual(attributed.string, source)
        let diff = ChatCodeParser.diffLines(oldText: "a\nb\nc", newText: "a\nx\nc")
        XCTAssertTrue(diff.contains("- b"))
        XCTAssertTrue(diff.contains("+ x"))
    }

    @MainActor
    func testImportFilesIntoProject() throws {
        let manager = FileManager.default
        let sourceDir = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: sourceDir, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: sourceDir) }
        let sourceFile = sourceDir.appendingPathComponent("script.lua")
        try Data("-- lua\nprint('hi')".utf8).write(to: sourceFile)

        let workspace = WorkspaceStore()
        let root = try XCTUnwrap(workspace.projectURL)
        workspace.importFiles([sourceFile], into: root)
        let imported = root.appendingPathComponent("script.lua")
        defer { try? workspace.delete(imported) }
        XCTAssertTrue(manager.fileExists(atPath: imported.path))
        XCTAssertTrue(workspace.entries(in: root).contains(imported))
        XCTAssertFalse(workspace.entries(in: root).contains(root))
    }
}

final class WebAndGameTests: XCTestCase {
    func testStripHTMLKeepsTextOnly() {
        let html = "<html><head><style>body{color:red}</style><script>var x=1;</script></head><body><p>Привет &amp; мир</p></body></html>"
        let text = WebAndFileToolKit.stripHTML(html)
        XCTAssertTrue(text.contains("Привет & мир"), text)
        XCTAssertFalse(text.contains("color:red"))
        XCTAssertFalse(text.contains("var x"))
    }

    func testInspectFileReportsTextStats() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("iide-inspect-\(UUID().uuidString).swift")
        try Data("let a = 1\nlet b = 2\n".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let report = try WebAndFileToolKit.inspectFile(at: url)
        XCTAssertEqual(report.fileExtension, "swift")
        XCTAssertTrue(report.isText)
        XCTAssertGreaterThanOrEqual(report.lineCount, 2)
        XCTAssertTrue(report.previewText.contains("let a"))
    }

    @MainActor
    func testFlappyControllerStepsScoresAndHeuristic() {
        let game = FlappySandboxController()
        game.reset()
        XCTAssertEqual(game.score, 0)
        XCTAssertFalse(game.isGameOver)
        var steps = 0
        while !game.isGameOver && steps < 400 {
            game.step(action: game.heuristicAction())
            steps += 1
        }
        XCTAssertGreaterThan(steps, 0)
        let snap = game.snapshot()
        XCTAssertEqual(snap.tick, game.tickCount)
        XCTAssertLessThanOrEqual(snap.gapTopY, snap.gapBottomY)
        if game.isGameOver {
            XCTAssertEqual(game.heuristicAction(), .restart)
        }
    }

    func testAgentJSONParsesWebAndCLIDTools() {
        let web = AgentJSON.parse("{\"tool\":{\"name\":\"web_search\",\"args\":{\"query\":\"swift async\"}}}").tool
        XCTAssertEqual(web?.name, .webSearch)
        let cli = AgentJSON.parse("{\"tool\":{\"name\":\"run_cli\",\"args\":{\"command\":\"grep TODO\"}}}").tool
        XCTAssertEqual(cli?.name, .runCLI)
        XCTAssertEqual(cli?.args["command"], "grep TODO")
    }

    func testLCSDiffKeepsContext() {
        let diff = ChatCodeParser.diffLines(oldText: "a\nb\nc\nd", newText: "a\nx\nc\nd")
        XCTAssertTrue(diff.contains("  a"))
        XCTAssertTrue(diff.contains("- b"))
        XCTAssertTrue(diff.contains("+ x"))
        XCTAssertTrue(diff.contains("  d"))
    }
}

final class PolyglotAndWorkspaceTests: XCTestCase {
    func testNativeCoreMetrics() {
        let metrics = NativeCoreBridge.analyze("func {\n  call(x)\n}\n")
        XCTAssertEqual(metrics.lineCount, 3)
        XCTAssertEqual(metrics.braceBalance, 0)
        XCTAssertEqual(metrics.parenBalance, 0)
        XCTAssertGreaterThan(metrics.wordCount, 0)
        let broken = NativeCoreBridge.analyze("([")
        XCTAssertEqual(broken.parenBalance, 1)
        XCTAssertEqual(broken.bracketBalance, 1)
    }

    func testHubAnalyzeAndExecuteJS() {
        let js = MultiLanguageEngineHub.language(id: "javascript")
        XCTAssertNotNil(js)
        let bad = MultiLanguageEngineHub.analyze(code: "if (x) {", language: js!)
        XCTAssertFalse(bad.isEmpty)
        let result = MultiLanguageEngineHub.executeLocally(code: "[1,2,3].map(x => x * 2).join(',')", language: js!)
        XCTAssertTrue(result.executedLocally)
        XCTAssertTrue(result.output.contains("2,4,6"), result.output)
        XCTAssertEqual(MultiLanguageEngineHub.languages.count, LanguageRegistry.all.count)
    }

    @MainActor
    func testCLIBundledJSTools() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("iide-js-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let cli = MultiEngineCLIRunner(projectRootProvider: { root })
        let stats = await cli.run("js iideLineStats('a\\nb\\nc').lines")
        XCTAssertTrue(stats.output.contains("3"), stats.output)
        let slug = await cli.run("js iideSlugify('Hello World 2026')")
        XCTAssertTrue(slug.output.contains("hello-world-2026"), slug.output)
    }

    @MainActor
    func testSnapshotsAndRollback() throws {
        let workspace = WorkspaceStore()
        let url = try workspace.createFile(named: "snap-\(UUID().uuidString.prefix(6)).txt")
        defer { try? workspace.delete(url) }
        try workspace.save("версия один", to: url)
        try workspace.save("версия два", to: url)
        XCTAssertFalse(workspace.snapshots.isEmpty)
        let message = workspace.rollbackLastChange()
        XCTAssertTrue(message.contains("Откат"), message)
        XCTAssertEqual(try workspace.read(url), "версия один")
    }

    @MainActor
    func testAttachExternalPhoneFolder() throws {
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("iide-ext-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        try Data("print('hi')".utf8).write(to: temp.appendingPathComponent("main.lua"))
        defer { try? FileManager.default.removeItem(at: temp) }

        let workspace = WorkspaceStore()
        workspace.attachPhoneFolder(from: temp)
        XCTAssertEqual(workspace.projectURL?.standardizedFileURL.path, temp.standardizedFileURL.path)
        XCTAssertTrue(workspace.isExternalPhoneFolder)
        XCTAssertFalse(workspace.folderDisplayName.isEmpty)
        XCTAssertTrue(workspace.files.contains { $0.lastPathComponent == "main.lua" })
        workspace.switchToLocalSandbox()
        XCTAssertFalse(workspace.isExternalPhoneFolder)
    }

    func testWorkModesGateFileChanges() {
        XCTAssertFalse(ChatAgentWorkMode.plan.allowsFileChanges)
        XCTAssertTrue(ChatAgentWorkMode.build.allowsFileChanges)
        XCTAssertTrue(ChatAgentWorkMode.plan.systemInstruction.contains("НЕ создавай"))
        XCTAssertTrue(ChatAgentWorkMode.build.systemInstruction.contains("write_file"))
    }
}
