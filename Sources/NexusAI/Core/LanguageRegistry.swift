import Foundation

/// Registry of language packs: extensions, keywords, comments, starter
/// template and lightweight local lint heuristics for 25+ languages.
struct LanguageSpec: Identifiable, Hashable {
    let id: String
    let name: String
    let extensions: [String]
    let fileNames: [String]
    let keywords: [String]
    let lineComment: String
    let starterSnippet: String
}

enum LanguageRegistry {
    static let all: [LanguageSpec] = [
        LanguageSpec(id: "swift", name: "Swift", extensions: ["swift"], fileNames: [], keywords: ["struct", "class", "actor", "protocol", "enum", "func", "var", "let", "async", "await", "guard", "defer", "import", "extension", "where"], lineComment: "//", starterSnippet: "import Foundation\n\nfunc run() {\n    print(\"Hello from IIde\")\n}\n"),
        LanguageSpec(id: "python", name: "Python", extensions: ["py"], fileNames: [], keywords: ["def", "class", "import", "from", "async", "await", "return", "if", "elif", "else", "for", "while", "try", "except", "with", "lambda", "None", "True", "False"], lineComment: "#", starterSnippet: "def main() -> None:\n    print('Hello from IIde')\n\n\nif __name__ == '__main__':\n    main()\n"),
        LanguageSpec(id: "javascript", name: "JavaScript", extensions: ["js", "mjs", "cjs"], fileNames: [], keywords: ["const", "let", "var", "function", "return", "if", "else", "for", "while", "async", "await", "import", "export", "class", "new", "try"], lineComment: "//", starterSnippet: "function main() {\n  console.log('Hello from IIde');\n}\n\nmain();\n"),
        LanguageSpec(id: "typescript", name: "TypeScript", extensions: ["ts"], fileNames: [], keywords: ["interface", "type", "const", "let", "function", "async", "await", "export", "import", "return", "enum", "implements", "readonly", "string", "number", "boolean"], lineComment: "//", starterSnippet: "export function main(): void {\n  console.log('Hello from IIde');\n}\n"),
        LanguageSpec(id: "jsx", name: "JSX", extensions: ["jsx"], fileNames: [], keywords: ["const", "function", "return", "import", "export", "default"], lineComment: "//", starterSnippet: "export default function App() {\n  return <div>Hello from IIde</div>;\n}\n"),
        LanguageSpec(id: "tsx", name: "TSX", extensions: ["tsx"], fileNames: [], keywords: ["interface", "type", "const", "function", "return", "import", "export", "default"], lineComment: "//", starterSnippet: "export default function App(): JSX.Element {\n  return <div>Hello from IIde</div>;\n}\n"),
        LanguageSpec(id: "lua", name: "Lua", extensions: ["lua"], fileNames: [], keywords: ["local", "function", "end", "if", "then", "else", "elseif", "for", "while", "do", "return", "and", "or", "not", "in"], lineComment: "--", starterSnippet: "local function main()\n    print(\"Hello from IIde\")\nend\n\nmain()\n"),
        LanguageSpec(id: "rust", name: "Rust", extensions: ["rs"], fileNames: [], keywords: ["fn", "let", "mut", "struct", "enum", "impl", "trait", "pub", "use", "match", "async", "await", "mod", "match", "loop", "move", "ref"], lineComment: "//", starterSnippet: "fn main() {\n    println!(\"Hello from IIde\");\n}\n"),
        LanguageSpec(id: "go", name: "Go", extensions: ["go"], fileNames: [], keywords: ["package", "func", "var", "const", "type", "struct", "interface", "go", "defer", "return", "if", "else", "for", "range", "import", "chan"], lineComment: "//", starterSnippet: "package main\n\nimport \"fmt\"\n\nfunc main() {\n\tfmt.Println(\"Hello from IIde\")\n}\n"),
        LanguageSpec(id: "c", name: "C", extensions: ["c", "h"], fileNames: [], keywords: ["int", "void", "char", "float", "double", "return", "if", "else", "for", "while", "struct", "typedef", "sizeof", "static", "const"], lineComment: "//", starterSnippet: "#include <stdio.h>\n\nint main(void) {\n    printf(\"Hello from IIde\\n\");\n    return 0;\n}\n"),
        LanguageSpec(id: "cpp", name: "C++", extensions: ["cpp", "hpp", "cc", "hh", "cxx"], fileNames: [], keywords: ["int", "void", "auto", "const", "class", "struct", "namespace", "template", "typename", "virtual", "public", "private", "return", "nullptr", "std"], lineComment: "//", starterSnippet: "#include <iostream>\n\nint main() {\n    std::cout << \"Hello from IIde\\n\";\n    return 0;\n}\n"),
        LanguageSpec(id: "csharp", name: "C#", extensions: ["cs"], fileNames: [], keywords: ["using", "namespace", "class", "struct", "public", "private", "static", "void", "async", "await", "return", "if", "foreach", "new", "var"], lineComment: "//", starterSnippet: "using System;\n\nclass Program {\n    static void Main() {\n        Console.WriteLine(\"Hello from IIde\");\n    }\n}\n"),
        LanguageSpec(id: "java", name: "Java", extensions: ["java"], fileNames: [], keywords: ["public", "class", "static", "void", "final", "extends", "implements", "interface", "package", "import", "return", "if", "new", "this"], lineComment: "//", starterSnippet: "public class Main {\n    public static void main(String[] args) {\n        System.out.println(\"Hello from IIde\");\n    }\n}\n"),
        LanguageSpec(id: "kotlin", name: "Kotlin", extensions: ["kt", "kts"], fileNames: [], keywords: ["fun", "val", "var", "class", "object", "package", "import", "when", "if", "else", "for", "while", "suspend", "data"], lineComment: "//", starterSnippet: "fun main() {\n    println(\"Hello from IIde\")\n}\n"),
        LanguageSpec(id: "dart", name: "Dart", extensions: ["dart"], fileNames: [], keywords: ["void", "class", "final", "const", "var", "import", "return", "if", "else", "for", "async", "await", "extends"], lineComment: "//", starterSnippet: "void main() {\n  print('Hello from IIde');\n}\n"),
        LanguageSpec(id: "php", name: "PHP", extensions: ["php"], fileNames: [], keywords: ["function", "class", "public", "private", "static", "return", "if", "else", "foreach", "echo", "namespace", "use"], lineComment: "//", starterSnippet: "<?php\n\nfunction main(): void {\n    echo \"Hello from IIde\\n\";\n}\n\nmain();\n"),
        LanguageSpec(id: "ruby", name: "Ruby", extensions: ["rb"], fileNames: [], keywords: ["def", "end", "class", "module", "require", "return", "if", "elsif", "else", "for", "while", "begin", "rescue", "puts", "nil"], lineComment: "#", starterSnippet: "def main\n  puts 'Hello from IIde'\nend\n\nmain\n"),
        LanguageSpec(id: "bash", name: "Bash / Zsh", extensions: ["sh", "zsh", "bash"], fileNames: [], keywords: ["if", "then", "fi", "for", "do", "done", "export", "local", "echo", "function", "set", "case", "esac"], lineComment: "#", starterSnippet: "#!/usr/bin/env bash\nset -euo pipefail\necho \"Hello from IIde\"\n"),
        LanguageSpec(id: "sql", name: "SQL", extensions: ["sql"], fileNames: [], keywords: ["SELECT", "FROM", "WHERE", "JOIN", "LEFT", "INNER", "INSERT", "UPDATE", "DELETE", "CREATE", "TABLE", "GROUP", "ORDER", "BY", "LIMIT"], lineComment: "--", starterSnippet: "SELECT 1 AS status;\n"),
        LanguageSpec(id: "html", name: "HTML", extensions: ["html", "htm"], fileNames: [], keywords: ["html", "head", "body", "div", "span", "script", "style", "meta", "link"], lineComment: "<!--", starterSnippet: "<!DOCTYPE html>\n<html lang=\"ru\">\n<head>\n<meta charset=\"utf-8\">\n<title>IIde</title>\n</head>\n<body></body>\n</html>\n"),
        LanguageSpec(id: "css", name: "CSS", extensions: ["css"], fileNames: [], keywords: ["color", "display", "margin", "padding", "font-size", "background", "flex", "grid"], lineComment: "/*", starterSnippet: "body {\n  margin: 0;\n}\n"),
        LanguageSpec(id: "scss", name: "SCSS", extensions: ["scss", "sass"], fileNames: [], keywords: ["@mixin", "@include", "@extend", "$color", "display", "margin"], lineComment: "//", starterSnippet: "$accent: #3f6fe0;\n\nbody { color: $accent; }\n"),
        LanguageSpec(id: "json", name: "JSON", extensions: ["json", "jsonc"], fileNames: [], keywords: [], lineComment: "//", starterSnippet: "{\n  \"app\": \"IIde\",\n  \"localFirst\": true\n}\n"),
        LanguageSpec(id: "yaml", name: "YAML", extensions: ["yaml", "yml"], fileNames: [], keywords: [], lineComment: "#", starterSnippet: "app: IIde\nlocalFirst: true\n"),
        LanguageSpec(id: "toml", name: "TOML", extensions: ["toml"], fileNames: [], keywords: [], lineComment: "#", starterSnippet: "title = \"IIde\"\n"),
        LanguageSpec(id: "xml", name: "XML", extensions: ["xml", "plist"], fileNames: [], keywords: [], lineComment: "<!--", starterSnippet: "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<root></root>\n"),
        LanguageSpec(id: "markdown", name: "Markdown", extensions: ["md", "markdown"], fileNames: [], keywords: [], lineComment: "", starterSnippet: "# Заголовок\n\nТекст.\n"),
        LanguageSpec(id: "dockerfile", name: "Dockerfile", extensions: [], fileNames: ["Dockerfile"], keywords: ["FROM", "RUN", "COPY", "ADD", "WORKDIR", "CMD", "ENTRYPOINT", "EXPOSE", "ENV"], lineComment: "#", starterSnippet: "FROM alpine:3.20\nWORKDIR /app\n"),
        LanguageSpec(id: "makefile", name: "Makefile", extensions: [], fileNames: ["Makefile", "makefile"], keywords: ["all", "clean", "build", "test"], lineComment: "#", starterSnippet: ".PHONY: all\nall:\n\t@echo \"Hello from IIde\"\n"),
    ]

    static func detect(forFileURL url: URL) -> LanguageSpec? {
        detect(forFileName: url.lastPathComponent)
    }

    static func detect(forFileName fileName: String) -> LanguageSpec? {
        if let byName = all.first(where: { $0.fileNames.contains(fileName) }) {
            return byName
        }
        let ext = (fileName as NSString).pathExtension.lowercased()
        guard !ext.isEmpty else { return nil }
        return all.first { $0.extensions.contains(ext) }
    }

    struct LintStats: Equatable {
        var lineCount: Int = 0
        var nonEmptyLines: Int = 0
        var todoCount: Int = 0
        var warnings: [String] = []
    }

    /// Local heuristic check: bracket balance outside strings/comments,
    /// TODO markers and basic size stats. Never claims to be a compiler.
    static func lint(_ text: String, spec: LanguageSpec?) -> LintStats {
        var stats = LintStats()
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        stats.lineCount = max(1, lines.count)
        stats.nonEmptyLines = lines.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count
        stats.todoCount = lines.filter { $0.contains("TODO") || $0.contains("FIXME") }.count

        var stack: [Character] = []
        var inString: Character? = nil
        var escaped = false
        var inLineComment = false
        var inBlockComment = false
        let lineComment = spec?.lineComment ?? ""
        let characters = Array(text)
        var index = 0
        let pairs: [Character: Character] = [")": "(", "]": "[", "}": "{"]
        while index < characters.count {
            let ch = characters[index]
            if inLineComment {
                if ch == "\n" { inLineComment = false }
                index += 1
                continue
            }
            if inBlockComment {
                if ch == "*" && index + 1 < characters.count && characters[index + 1] == "/" {
                    inBlockComment = false
                    index += 2
                    continue
                }
                index += 1
                continue
            }
            if let quote = inString {
                if escaped { escaped = false }
                else if ch == "\\" { escaped = true }
                else if ch == quote { inString = nil }
                index += 1
                continue
            }
            if !lineComment.isEmpty {
                let marker = Array(lineComment)
                if index + marker.count <= characters.count,
                   Array(characters[index..<(index + marker.count)]) == marker {
                    if lineComment == "/*" { inBlockComment = true; index += 2 }
                    else { inLineComment = true; index += marker.count }
                    continue
                }
            }
            if ch == "\"" || ch == "'" || ch == "`" {
                inString = ch
                index += 1
                continue
            }
            if ch == "(" || ch == "[" || ch == "{" {
                stack.append(ch)
            } else if let need = pairs[ch] {
                if stack.last == need { stack.removeLast() }
                else { stats.warnings.append("Несбалансированная скобка «\(ch)»") }
            }
            index += 1
        }
        if let quote = inString { stats.warnings.append("Незакрытая строка \(quote)") }
        if !stack.isEmpty { stats.warnings.append("Незакрытые скобки: \(stack.map(String.init).joined(separator: " "))") }
        if inBlockComment { stats.warnings.append("Незакрытый блочный комментарий") }
        return stats
    }
}
