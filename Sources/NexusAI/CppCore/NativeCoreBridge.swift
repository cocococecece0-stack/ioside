import Foundation

struct SwiftTextMetrics: Equatable {
    let lineCount: Int
    let charCount: Int
    let braceBalance: Int
    let parenBalance: Int
    let bracketBalance: Int
    let wordCount: Int
}

/// Bridges the native C++ text-analysis core into Swift.
/// The C++ side runs the hot counting loop over UTF-8 bytes.
enum NativeCoreBridge {
    static func analyze(_ text: String) -> SwiftTextMetrics {
        let utf8 = [UInt8](text.utf8)
        let raw: IIdeTextMetrics = utf8.withUnsafeBufferPointer { buf in
            guard let base = buf.baseAddress else {
                return IIdeTextMetrics(line_count: 0, char_count: 0, brace_balance: 0,
                                       paren_balance: 0, bracket_balance: 0, word_count: 0)
            }
            return iide_analyze_text(base, buf.count)
        }
        return SwiftTextMetrics(
            lineCount: Int(raw.line_count),
            charCount: Int(raw.char_count),
            braceBalance: Int(raw.brace_balance),
            parenBalance: Int(raw.paren_balance),
            bracketBalance: Int(raw.bracket_balance),
            wordCount: Int(raw.word_count)
        )
    }
}
