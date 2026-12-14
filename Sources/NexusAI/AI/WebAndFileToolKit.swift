import Foundation

struct WebSearchHit: Identifiable, Codable, Hashable {
    let id: UUID
    let title: String
    let snippet: String
    let url: String

    init(id: UUID = UUID(), title: String, snippet: String, url: String) {
        self.id = id
        self.title = title
        self.snippet = snippet
        self.url = url
    }
}

struct FileInspectionReport: Codable, Hashable {
    let fileName: String
    let path: String
    let fileExtension: String
    let sizeBytes: Int
    let lineCount: Int
    let isText: Bool
    let previewText: String
}

enum WebAndFileToolKit {
    /// Web search without a custom backend (DuckDuckGo Instant Answer API + HTML fallback).
    static func webSearch(query: String, limit: Int = 6) async throws -> [WebSearchHit] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw NSError(domain: "WebTool", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Пустой поисковый запрос"
            ])
        }

        var components = URLComponents(string: "https://api.duckduckgo.com/")!
        components.queryItems = [
            URLQueryItem(name: "q", value: trimmed),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "no_html", value: "1"),
            URLQueryItem(name: "skip_disambig", value: "1")
        ]

        guard let apiURL = components.url else { throw URLError(.badURL) }

        var req = URLRequest(url: apiURL)
        req.timeoutInterval = 20
        req.setValue("IIde-iOS-Agent/1.0", forHTTPHeaderField: "User-Agent")

        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }

        var hits: [WebSearchHit] = []
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let abstractText = json["AbstractText"] as? String,
               !abstractText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let heading = (json["Heading"] as? String) ?? trimmed
                let abstractURL = (json["AbstractURL"] as? String)
                    ?? "https://duckduckgo.com/?q=\(trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")"
                hits.append(WebSearchHit(title: heading, snippet: abstractText, url: abstractURL))
            }

            if let related = json["RelatedTopics"] as? [[String: Any]] {
                for item in related {
                    if hits.count >= limit { break }
                    if let topics = item["Topics"] as? [[String: Any]] {
                        for sub in topics {
                            if hits.count >= limit { break }
                            if let hit = parseDDGTopic(sub) { hits.append(hit) }
                        }
                    } else if let hit = parseDDGTopic(item) {
                        hits.append(hit)
                    }
                }
            }
        }

        if hits.isEmpty {
            return try await fallbackHTMLSearch(query: trimmed, limit: limit)
        }

        return Array(hits.prefix(limit))
    }

    private static func parseDDGTopic(_ dict: [String: Any]) -> WebSearchHit? {
        guard let text = dict["Text"] as? String,
              let firstURL = dict["FirstURL"] as? String,
              !text.isEmpty, !firstURL.isEmpty else { return nil }
        let title = String(text.prefix(80))
        return WebSearchHit(title: title, snippet: text, url: firstURL)
    }

    private static func fallbackHTMLSearch(query: String, limit: Int) async throws -> [WebSearchHit] {
        var comps = URLComponents(string: "https://html.duckduckgo.com/html/")!
        comps.queryItems = [URLQueryItem(name: "q", value: query)]
        guard let url = comps.url else { throw URLError(.badURL) }

        var req = URLRequest(url: url)
        req.timeoutInterval = 20
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")

        let (data, _) = try await URLSession.shared.data(for: req)
        let html = String(data: data, encoding: .utf8) ?? ""
        let plain = stripHTML(html)
        let lines = plain.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count > 25 }

        return lines.prefix(limit).enumerated().map { idx, line in
            WebSearchHit(
                title: "Результат \(idx + 1): \(query)",
                snippet: String(line.prefix(280)),
                url: "https://duckduckgo.com/?q=\(query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")"
            )
        }
    }

    /// Loads a web page and returns its cleaned readable text fragment.
    static func fetchWebPage(urlString: String, maxChars: Int = 12_000) async throws -> String {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            throw NSError(domain: "WebTool", code: 2, userInfo: [
                NSLocalizedDescriptionKey: "Некорректный HTTP/HTTPS URL"
            ])
        }

        var req = URLRequest(url: url)
        req.timeoutInterval = 25
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")

        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }

        let raw = String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .ascii)
            ?? ""
        let cleaned = stripHTML(raw)
        if cleaned.count <= maxChars { return cleaned }
        return String(cleaned.prefix(maxChars)) + "\n\n... [обрезано до \(maxChars) символов]"
    }

    /// Detailed inspection of a local project file.
    static func inspectFile(at fileURL: URL, maxPreviewChars: Int = 30_000) throws -> FileInspectionReport {
        let attrs = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        let size = (attrs[.size] as? NSNumber)?.intValue ?? 0
        let ext = fileURL.pathExtension.lowercased()

        if let text = try? String(contentsOf: fileURL, encoding: .utf8) {
            let linesCount = text.components(separatedBy: .newlines).count
            let preview = text.count > maxPreviewChars
                ? String(text.prefix(maxPreviewChars)) + "\n\n... [показаны первые \(maxPreviewChars) символов]"
                : text
            return FileInspectionReport(
                fileName: fileURL.lastPathComponent,
                path: fileURL.path,
                fileExtension: ext,
                sizeBytes: size,
                lineCount: linesCount,
                isText: true,
                previewText: preview
            )
        } else {
            return FileInspectionReport(
                fileName: fileURL.lastPathComponent,
                path: fileURL.path,
                fileExtension: ext,
                sizeBytes: size,
                lineCount: 0,
                isText: false,
                previewText: "[Бинарный файл, \(size) байт]"
            )
        }
    }

    static func stripHTML(_ html: String) -> String {
        let withoutScripts = html
            .replacingOccurrences(of: #"(?is)<script[^>]*>.*?</script>"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"(?is)<style[^>]*>.*?</style>"#, with: " ", options: .regularExpression)
        let withoutTags = withoutScripts
            .replacingOccurrences(of: #"(?s)<[^>]+>"#, with: " ", options: .regularExpression)
        let decoded = withoutTags
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&nbsp;", with: " ")
        return decoded
            .replacingOccurrences(of: #"[ \t]+"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
