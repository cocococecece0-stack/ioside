import SwiftUI
import WebKit
import Combine

struct HTMLConsoleEntry: Identifiable, Equatable {
    enum Level: String, Equatable {
        case log = "LOG"
        case warn = "WARN"
        case error = "ERROR"
    }

    let id = UUID()
    let level: Level
    let message: String
    let timestamp: Date
}

@MainActor
final class HTMLRunnerController: ObservableObject {
    @Published var consoleEntries: [HTMLConsoleEntry] = []
    @Published var reloadTrigger: UUID = UUID()
    @Published var isLoading: Bool = true
    @Published var currentTitle: String = "HTML Preview"

    let htmlFileURL: URL
    let allowingReadAccessTo: URL

    init(htmlFileURL: URL, allowingReadAccessTo: URL? = nil) {
        self.htmlFileURL = htmlFileURL
        self.allowingReadAccessTo = allowingReadAccessTo ?? htmlFileURL.deletingLastPathComponent()
    }

    func appendLog(levelRaw: String, message: String) {
        let level: HTMLConsoleEntry.Level
        switch levelRaw.lowercased() {
        case "warn", "warning": level = .warn
        case "error": level = .error
        default: level = .log
        }
        consoleEntries.append(HTMLConsoleEntry(level: level, message: message, timestamp: Date()))
        if consoleEntries.count > 400 {
            consoleEntries.removeFirst(consoleEntries.count - 400)
        }
    }

    func clearConsole() { consoleEntries.removeAll() }

    func reload() {
        isLoading = true
        reloadTrigger = UUID()
    }

    var formattedErrorsForAgent: String {
        let issues = consoleEntries.filter { $0.level == .error || $0.level == .warn }
        let target = issues.isEmpty ? Array(consoleEntries.suffix(30)) : Array(issues.suffix(30))
        if target.isEmpty {
            return "Консоль HTML (\(htmlFileURL.lastPathComponent)) пуста — ошибок не зафиксировано."
        }
        let lines = target.map { "[\($0.level.rawValue)] \($0.message)" }.joined(separator: "\n")
        return """
        Логи запуска HTML-файла `\(htmlFileURL.lastPathComponent)`:
        ```text
        \(lines)
        ```
        Найди причину ошибок/предупреждений и исправь код в проекте.
        """
    }
}

private struct WebViewBridgeContainer: UIViewRepresentable {
    let htmlFileURL: URL
    let allowingReadAccessTo: URL
    let reloadTrigger: UUID
    @Binding var isLoading: Bool
    @Binding var pageTitle: String
    let onConsole: (String, String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true

        let controller = WKUserContentController()
        controller.add(context.coordinator, name: "iideConsole")
        let bridgeScript = WKUserScript(
            source: Self.consoleHookJavaScript,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        controller.addUserScript(bridgeScript)
        config.userContentController = controller

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = UIColor.black
        webView.scrollView.backgroundColor = UIColor.black
        context.coordinator.webView = webView
        context.coordinator.loadTarget(into: webView)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.parent = self
        if context.coordinator.lastAppliedTrigger != reloadTrigger {
            context.coordinator.lastAppliedTrigger = reloadTrigger
            context.coordinator.loadTarget(into: webView)
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var parent: WebViewBridgeContainer
        weak var webView: WKWebView?
        var lastAppliedTrigger: UUID

        init(parent: WebViewBridgeContainer) {
            self.parent = parent
            self.lastAppliedTrigger = parent.reloadTrigger
        }

        func loadTarget(into webView: WKWebView) {
            let folder = parent.allowingReadAccessTo
            let accessed = folder.startAccessingSecurityScopedResource()
            defer { if accessed { folder.stopAccessingSecurityScopedResource() } }
            if FileManager.default.fileExists(atPath: parent.htmlFileURL.path) {
                webView.loadFileURL(parent.htmlFileURL, allowingReadAccessTo: folder)
            } else if let htmlString = try? String(contentsOf: parent.htmlFileURL, encoding: .utf8) {
                webView.loadHTMLString(htmlString, baseURL: folder)
            } else {
                parent.onConsole("error", "Файл не найден: \(parent.htmlFileURL.path)")
            }
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "iideConsole",
                  let dict = message.body as? [String: Any],
                  let level = dict["level"] as? String,
                  let text = dict["message"] as? String else { return }
            DispatchQueue.main.async {
                self.parent.onConsole(level, text)
            }
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            DispatchQueue.main.async { self.parent.isLoading = true }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            DispatchQueue.main.async {
                self.parent.isLoading = false
                if let title = webView.title, !title.isEmpty {
                    self.parent.pageTitle = title
                }
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            DispatchQueue.main.async {
                self.parent.isLoading = false
                self.parent.onConsole("error", "Navigation error: \(error.localizedDescription)")
            }
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            DispatchQueue.main.async {
                self.parent.isLoading = false
                self.parent.onConsole("error", "Load error: \(error.localizedDescription)")
            }
        }
    }

    private static let consoleHookJavaScript = """
    (function() {
      function sendToIIde(level, args) {
        try {
          const text = Array.from(args).map(function(item) {
            if (typeof item === 'object' && item !== null) {
              try { return JSON.stringify(item); } catch (e) { return String(item); }
            }
            return String(item);
          }).join(' ');
          if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.iideConsole) {
            window.webkit.messageHandlers.iideConsole.postMessage({ level: level, message: text });
          }
        } catch (_) {}
      }

      const origLog = console.log;
      const origWarn = console.warn;
      const origError = console.error;

      console.log = function() {
        sendToIIde('log', arguments);
        if (origLog) origLog.apply(console, arguments);
      };
      console.warn = function() {
        sendToIIde('warn', arguments);
        if (origWarn) origWarn.apply(console, arguments);
      };
      console.error = function() {
        sendToIIde('error', arguments);
        if (origError) origError.apply(console, arguments);
      };

      window.addEventListener('error', function(event) {
        const msg = (event.message || 'Unknown error') +
          (event.filename ? ' (' + event.filename + ':' + event.lineno + ')' : '');
        sendToIIde('error', [msg]);
      });

      window.addEventListener('unhandledrejection', function(event) {
        sendToIIde('error', ['Unhandled Promise Rejection: ' + String(event.reason)]);
      });
    })();
    """
}

struct HTMLRunnerView: View {
    @StateObject private var controller: HTMLRunnerController
    var onSendLogsToAgent: ((String) -> Void)?

    init(
        htmlFileURL: URL,
        allowingReadAccessTo: URL? = nil,
        onSendLogsToAgent: ((String) -> Void)? = nil
    ) {
        _controller = StateObject(
            wrappedValue: HTMLRunnerController(
                htmlFileURL: htmlFileURL,
                allowingReadAccessTo: allowingReadAccessTo
            )
        )
        self.onSendLogsToAgent = onSendLogsToAgent
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(controller.currentTitle)
                        .font(.subheadline.bold())
                        .lineLimit(1)
                    Text(controller.htmlFileURL.lastPathComponent)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                if controller.isLoading {
                    ProgressView().controlSize(.small)
                }
                Button {
                    controller.reload()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(.secondarySystemBackground))

            WebViewBridgeContainer(
                htmlFileURL: controller.htmlFileURL,
                allowingReadAccessTo: controller.allowingReadAccessTo,
                reloadTrigger: controller.reloadTrigger,
                isLoading: $controller.isLoading,
                pageTitle: $controller.currentTitle,
                onConsole: { level, msg in
                    controller.appendLog(levelRaw: level, message: msg)
                }
            )
            .frame(maxHeight: .infinity)

            Divider()

            VStack(spacing: 6) {
                HStack {
                    Text("Console (\(controller.consoleEntries.count))")
                        .font(.caption.monospaced().bold())
                    Spacer()
                    if let onSendLogsToAgent {
                        Button("В агент") {
                            onSendLogsToAgent(controller.formattedErrorsForAgent)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.mini)
                    }
                    Button("Очистить") {
                        controller.clearConsole()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        if controller.consoleEntries.isEmpty {
                            Text("Ожидание вывода console.log / ошибок...")
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(controller.consoleEntries) { entry in
                                Text("[\(entry.level.rawValue)] \(entry.message)")
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(color(for: entry.level))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .textSelection(.enabled)
                            }
                        }
                    }
                }
                .frame(height: 120)
            }
            .padding(10)
            .background(Color(.systemBackground))
        }
        .navigationTitle("HTML Runner")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func color(for level: HTMLConsoleEntry.Level) -> Color {
        switch level {
        case .log: return .primary
        case .warn: return .yellow
        case .error: return .red
        }
    }
}
