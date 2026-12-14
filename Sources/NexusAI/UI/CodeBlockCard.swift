import SwiftUI
import UIKit

enum ChatSegment: Equatable {
    case text(String)
    case code(language: String, code: String)
}

enum ChatCodeParser {
    /// Splits an assistant message into plain text and fenced code blocks.
    /// An unclosed trailing fence (still streaming) is treated as code.
    static func parse(_ text: String) -> [ChatSegment] {
        var segments: [ChatSegment] = []
        var remaining = text[...]
        while let open = remaining.range(of: "```") {
            let before = String(remaining[..<open.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !before.isEmpty { segments.append(.text(before)) }
            let afterOpen = remaining[open.upperBound...]
            // Language tag runs to the first newline.
            let newline = afterOpen.firstIndex(of: "\n") ?? afterOpen.endIndex
            let language = String(afterOpen[..<newline]).trimmingCharacters(in: .whitespaces)
            let bodyStart = newline == afterOpen.endIndex ? newline : afterOpen.index(after: newline)
            if let close = afterOpen.range(of: "```", range: bodyStart..<afterOpen.endIndex) {
                let code = String(afterOpen[bodyStart..<close.lowerBound])
                    .trimmingCharacters(in: .newlines)
                segments.append(.code(language: language, code: code))
                remaining = afterOpen[close.upperBound...]
            } else {
                let code = String(afterOpen[bodyStart...]).trimmingCharacters(in: .newlines)
                if !code.isEmpty { segments.append(.code(language: language, code: code)) }
                remaining = ""
                break
            }
        }
        let tail = String(remaining).trimmingCharacters(in: .whitespacesAndNewlines)
        if !tail.isEmpty { segments.append(.text(tail)) }
        return segments
    }

    static func suggestedFileName(language: String) -> String {
        let ext: String
        switch language.lowercased() {
        case "swift": ext = "swift"
        case "python", "py": ext = "py"
        case "javascript", "js": ext = "js"
        case "typescript", "ts": ext = "ts"
        case "lua": ext = "lua"
        case "rust", "rs": ext = "rs"
        case "go": ext = "go"
        case "json": ext = "json"
        case "bash", "sh", "shell", "zsh": ext = "sh"
        case "html": ext = "html"
        case "css": ext = "css"
        case "sql": ext = "sql"
        case "markdown", "md": ext = "md"
        case "c": ext = "c"
        case "cpp", "c++": ext = "cpp"
        case "java": ext = "java"
        case "kotlin", "kt": ext = "kt"
        default: ext = "txt"
        }
        if let spec = LanguageRegistry.all.first(where: { $0.extensions.contains(ext) }) {
            return "snippet.\(spec.extensions.first ?? ext)"
        }
        return "snippet.\(ext)"
    }

    /// Line diff via LCS (longest common subsequence), with a
    /// prefix/suffix fallback for very large inputs.
    static func diffLines(oldText: String, newText: String) -> [String] {
        let oldLines = oldText.isEmpty ? [String]() : oldText.components(separatedBy: "\n")
        let newLines = newText.isEmpty ? [String]() : newText.components(separatedBy: "\n")
        if oldLines.count * newLines.count > 250_000 {
            return prefixSuffixDiff(oldLines: oldLines, newLines: newLines)
        }
        let n = oldLines.count, m = newLines.count
        var dp = [[Int]](repeating: [Int](repeating: 0, count: m + 1), count: n + 1)
        for i in stride(from: n - 1, through: 0, by: -1) {
            for j in stride(from: m - 1, through: 0, by: -1) {
                dp[i][j] = oldLines[i] == newLines[j]
                    ? dp[i + 1][j + 1] + 1
                    : max(dp[i + 1][j], dp[i][j + 1])
            }
        }
        var result: [String] = []
        var i = 0, j = 0
        while i < n, j < m {
            if oldLines[i] == newLines[j] {
                result.append("  \(oldLines[i])"); i += 1; j += 1
            } else if dp[i + 1][j] >= dp[i][j + 1] {
                result.append("- \(oldLines[i])"); i += 1
            } else {
                result.append("+ \(newLines[j])"); j += 1
            }
        }
        while i < n { result.append("- \(oldLines[i])"); i += 1 }
        while j < m { result.append("+ \(newLines[j])"); j += 1 }
        return result
    }

    private static func prefixSuffixDiff(oldLines: [String], newLines: [String]) -> [String] {
        var prefix = 0
        while prefix < oldLines.count, prefix < newLines.count, oldLines[prefix] == newLines[prefix] {
            prefix += 1
        }
        var suffix = 0
        while suffix < (oldLines.count - prefix), suffix < (newLines.count - prefix),
              oldLines[oldLines.count - 1 - suffix] == newLines[newLines.count - 1 - suffix] {
            suffix += 1
        }
        var result: [String] = []
        result.append(contentsOf: oldLines[..<prefix].map { "  \($0)" })
        for line in oldLines[prefix..<(oldLines.count - suffix)] { result.append("- \(line)") }
        for line in newLines[prefix..<(newLines.count - suffix)] { result.append("+ \(line)") }
        result.append(contentsOf: oldLines[(oldLines.count - suffix)...].map { "  \($0)" })
        return result
    }
}

struct CodeBlockCard: View {
    @Environment(\.colorScheme) private var scheme
    let language: String
    let code: String
    let workspace: WorkspaceStore
    var canApply: Bool = true

    @State private var copied = false
    @State private var status: String?
    @State private var createdURL: URL?
    @State private var showCreateSheet = false
    @State private var showInsertSheet = false
    @State private var showDiffSheet = false
    @State private var fileName = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(language.isEmpty ? "код" : language)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.accent)
                Spacer()
                if let createdURL {
                    NavigationLink { FileEditorView(fileURL: createdURL) } label: {
                        Label("Открыть", systemImage: "arrow.up.right.square")
                            .font(.caption.weight(.semibold)).foregroundStyle(Theme.green)
                    }
                }
            }
            Text(code)
                .font(.system(size: 12.5, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            actions
            if let status {
                Text(status).font(.caption2).foregroundStyle(Theme.green)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface2(scheme), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.border(scheme), lineWidth: 1))
        .sheet(isPresented: $showCreateSheet) { createSheet }
        .sheet(isPresented: $showInsertSheet) { insertSheet }
        .sheet(isPresented: $showDiffSheet) { diffSheet }
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Button {
                UIPasteboard.general.string = code
                copied = true
                Task {
                    try? await Task.sleep(for: .seconds(2))
                    copied = false
                }
            } label: {
                actionLabel(copied ? "Скопировано" : "Копировать", icon: copied ? "checkmark" : "doc.on.doc")
            }
            if canApply {
                Button {
                    fileName = ChatCodeParser.suggestedFileName(language: language)
                    showCreateSheet = true
                } label: { actionLabel("Создать файл", icon: "doc.badge.plus") }
                Button { showInsertSheet = true } label: { actionLabel("В файл", icon: "square.and.pencil") }
            }
            Button { showDiffSheet = true } label: { actionLabel("Diff", icon: "arrow.triangle.branch") }
        }
        .font(.caption.weight(.semibold))
    }

    private func actionLabel(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(Theme.accent.opacity(0.14), in: Capsule())
            .foregroundStyle(Theme.accent)
            .lineLimit(1).minimumScaleFactor(0.8)
    }

    private var createSheet: some View {
        NavigationStack {
            Form {
                TextField("Имя файла", text: $fileName)
                    .autocapitalization(.none).autocorrectionDisabled()
                Text("Файл будет создан в корне активного проекта с этим кодом.")
                    .font(.caption).foregroundStyle(.secondary)
                if let status { Text(status).font(.caption) }
            }
            .navigationTitle("Новый файл из чата")
            .toolbar {
                Button("Отмена") { showCreateSheet = false }
                Button("Создать") { createFileFromCode() }
                    .fontWeight(.semibold)
            }
        }
        .presentationDetents([.medium])
    }

    private func createFileFromCode() {
        do {
            let url = try workspace.createFile(named: fileName)
            try workspace.save(code + "\n", to: url)
            createdURL = url
            status = "Создан файл: \(workspace.relativePath(url))"
            showCreateSheet = false
        } catch {
            status = "Ошибка: \(error.localizedDescription)"
        }
    }

    private var insertSheet: some View {
        NavigationStack {
            List(workspace.files, id: \.self) { file in
                Button {
                    insertInto(file)
                    showInsertSheet = false
                } label: {
                    Label(workspace.relativePath(file), systemImage: "doc.text")
                }
            }
            .navigationTitle("Вставить в файл")
            .toolbar { Button("Отмена") { showInsertSheet = false } }
            .overlay {
                if workspace.files.isEmpty {
                    Text("В проекте пока нет файлов. Создайте файл кнопкой выше.")
                        .font(.subheadline).foregroundStyle(.secondary).padding()
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func insertInto(_ file: URL) {
        do {
            let existing = try workspace.read(file)
            let updated = existing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? code + "\n"
                : existing + "\n" + code + "\n"
            try workspace.save(updated, to: file)
            status = "Код добавлен в \(workspace.relativePath(file))"
        } catch {
            status = "Ошибка: \(error.localizedDescription)"
        }
    }

    private var diffSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Новый код из сообщения").font(.caption.weight(.bold))
                    ForEach(Array(diffLinesToShow.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(foreground(for: line))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                }
                .padding(14)
            }
            .navigationTitle("Diff")
            .toolbar { Button("Готово") { showDiffSheet = false } }
        }
        .presentationDetents([.medium, .large])
    }

    private var diffLinesToShow: [String] {
        let name = ChatCodeParser.suggestedFileName(language: language)
        let existing = workspace.files.first { $0.lastPathComponent == name }
        let oldText = existing.flatMap { try? workspace.read($0) } ?? ""
        return ChatCodeParser.diffLines(oldText: oldText, newText: code)
    }

    private func foreground(for line: String) -> Color {
        if line.hasPrefix("+ ") || line == "+" { return Theme.green }
        if line.hasPrefix("- ") || line == "-" { return Theme.red }
        return Theme.muted(scheme)
    }
}
