import SwiftUI
import WebKit

/// Offline help rendered from the bundled HTML/CSS/JS in Resources/.
struct HelpView: View {
    var body: some View {
        Group {
            if let url = Bundle.main.url(forResource: "help", withExtension: "html") {
                HelpWebView(url: url)
            } else {
                Text("Файл справки не найден в бандле приложения.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle("Справка")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct HelpWebView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> WKWebView {
        let view = WKWebView()
        view.scrollView.contentInsetAdjustmentBehavior = .always
        return view
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        let base = url.deletingLastPathComponent()
        webView.loadFileURL(url, allowingReadAccessTo: base)
    }
}
