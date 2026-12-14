import SwiftUI
import UIKit
import WebKit

/// UITextView-backed code editor with a mobile symbol accessory bar:
/// braces/brackets, arrows, quotes, Tab, Undo and Redo insert at the cursor.
struct CodeTextEditor: UIViewRepresentable {
    @Binding var text: String

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.delegate = context.coordinator
        view.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        view.backgroundColor = .clear
        view.textColor = .label
        view.autocapitalizationType = .none
        view.autocorrectionType = .no
        view.smartQuotesType = .no
        view.smartDashesType = .no
        view.smartInsertDeleteType = .no
        view.textContainerInset = UIEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        view.inputAccessoryView = context.coordinator.makeAccessoryBar(for: view)
        context.coordinator.textView = view
        return view
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        guard textView.text != text else { return }
        let selected = textView.selectedRange
        textView.text = text
        let length = (textView.text as NSString).length
        textView.selectedRange = NSRange(location: min(selected.location, length),
                                         length: min(selected.length, max(0, length - selected.location)))
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        @Binding private var text: String
        weak var textView: UITextView?
        private let symbols = ["{", "}", "[", "]", "(", ")", ";", "=", "->", "=>",
                               "/", "_", "\"", "'", ".", ":"]

        init(text: Binding<String>) { _text = text }

        func textViewDidChange(_ textView: UITextView) {
            text = textView.text
        }

        func makeAccessoryBar(for view: UITextView) -> UIToolbar {
            let toolbar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 0, height: 44))
            var items: [UIBarButtonItem] = []
            items.append(UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil))
            for (index, symbol) in symbols.enumerated() {
                let item = UIBarButtonItem(title: symbol, style: .plain, target: self, action: #selector(insertSymbol(_:)))
                item.tag = index
                item.setTitleTextAttributes([.font: UIFont.monospacedSystemFont(ofSize: 16, weight: .semibold)], for: .normal)
                items.append(item)
            }
            let tab = UIBarButtonItem(title: "Tab", style: .plain, target: self, action: #selector(insertTab))
            let undo = UIBarButtonItem(image: UIImage(systemName: "arrow.uturn.backward"),
                                       style: .plain, target: self, action: #selector(performUndo))
            let redo = UIBarButtonItem(image: UIImage(systemName: "arrow.uturn.forward"),
                                       style: .plain, target: self, action: #selector(performRedo))
            let done = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(dismissKeyboard))
            items.append(contentsOf: [tab, undo, redo, done])
            toolbar.items = items
            toolbar.sizeToFit()
            return toolbar
        }

        @objc private func insertSymbol(_ sender: UIBarButtonItem) {
            guard symbols.indices.contains(sender.tag) else { return }
            insert(symbols[sender.tag])
        }

        @objc private func insertTab() { insert("    ") }

        @objc private func performUndo() { textView?.undoManager?.undo() }
        @objc private func performRedo() { textView?.undoManager?.redo() }
        @objc private func dismissKeyboard() { textView?.resignFirstResponder() }

        private func insert(_ value: String) {
            guard let view = textView else { return }
            let nsText = (view.text ?? "") as NSString
            let range = view.selectedRange
            let clamped = NSRange(location: min(range.location, nsText.length),
                                  length: min(range.length, max(0, nsText.length - range.location)))
            let updated = nsText.replacingCharacters(in: clamped, with: value)
            view.text = updated
            view.selectedRange = NSRange(location: clamped.location + (value as NSString).length, length: 0)
            text = updated
        }
    }
}

/// Read-only highlighted preview generated from the language pack:
/// comments, strings, keywords and numbers get distinct colors.
struct HighlightedCodeView: UIViewRepresentable {
    let text: String
    let spec: LanguageSpec?

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.isEditable = false
        view.isSelectable = true
        view.backgroundColor = .clear
        view.textContainerInset = UIEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        view.attributedText = HighlightedCode.attributed(text: text, spec: spec)
    }
}

enum HighlightedCode {
    static func attributed(text: String, spec: LanguageSpec?) -> NSAttributedString {
        let font = UIFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        let baseAttributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.label]
        let result = NSMutableAttributedString()
        let chars = Array(text)
        let keywords = Set(spec?.keywords ?? [])
        let lineComment = spec?.lineComment ?? ""
        let keywordColor = UIColor(red: 0.55, green: 0.35, blue: 0.95, alpha: 1)

        var plainStart = 0
        func flushPlain(upTo end: Int) {
            guard end > plainStart else { return }
            result.append(NSAttributedString(string: String(chars[plainStart..<end]), attributes: baseAttributes))
        }
        func appendToken(_ range: Range<Int>, _ color: UIColor) {
            flushPlain(upTo: range.lowerBound)
            var attributes = baseAttributes
            attributes[.foregroundColor] = color
            result.append(NSAttributedString(string: String(chars[range]), attributes: attributes))
            plainStart = range.upperBound
        }

        var index = 0
        while index < chars.count {
            let ch = chars[index]
            if ch == "/", index + 1 < chars.count, chars[index + 1] == "*" {
                var end = index + 2
                while end + 1 < chars.count, !(chars[end] == "*" && chars[end + 1] == "/") { end += 1 }
                let rangeEnd = min(end + 2, chars.count)
                appendToken(index..<rangeEnd, .systemGray)
                index = rangeEnd
                continue
            }
            if !lineComment.isEmpty, lineComment != "/*", lineComment != "<!--" {
                let marker = Array(lineComment)
                if index + marker.count <= chars.count,
                   Array(chars[index..<(index + marker.count)]) == marker {
                    var end = index
                    while end < chars.count, chars[end] != "\n" { end += 1 }
                    appendToken(index..<end, .systemGray)
                    index = end
                    continue
                }
            }
            if ch == "\"" || ch == "'" || ch == "`" {
                let quote = ch
                var end = index + 1
                var escaped = false
                while end < chars.count {
                    let current = chars[end]
                    if escaped { escaped = false }
                    else if current == "\\" { escaped = true }
                    else if current == quote { end += 1; break }
                    else if current == "\n" && quote != "`" { break }
                    end += 1
                }
                appendToken(index..<end, .systemOrange)
                index = end
                continue
            }
            if ch.isLetter || ch == "_" {
                var end = index
                while end < chars.count, chars[end].isLetter || chars[end].isNumber || chars[end] == "_" { end += 1 }
                let word = String(chars[index..<end])
                if keywords.contains(word) { appendToken(index..<end, keywordColor) }
                index = end
                continue
            }
            if ch.isNumber {
                var end = index
                while end < chars.count, chars[end].isNumber || chars[end] == "." || chars[end] == "_" { end += 1 }
                appendToken(index..<end, .systemTeal)
                index = end
                continue
            }
            index += 1
        }
        flushPlain(upTo: chars.count)
        return result
    }
}


/// Live HTML preview (WKWebView) for .html project files, e.g. games made
/// by the agent. Loads the file from disk with read access to its folder
/// so relative assets (css/js/images next to it) also work.
struct WebPreviewView: UIViewRepresentable {
    let fileURL: URL

    func makeUIView(context: Context) -> WKWebView {
        let view = WKWebView()
        view.scrollView.contentInsetAdjustmentBehavior = .always
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        if view.url != fileURL {
            view.loadFileURL(fileURL, allowingReadAccessTo: fileURL.deletingLastPathComponent())
        }
    }
}
