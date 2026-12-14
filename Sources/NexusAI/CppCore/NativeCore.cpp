#include "NativeCore.hpp"

extern "C" IIdeTextMetrics iide_analyze_text(const char* text, size_t length) {
    IIdeTextMetrics metrics{0, 0, 0, 0, 0, 0};
    if (!text || length == 0) {
        return metrics;
    }

    bool inWord = false;
    metrics.line_count = 1;
    metrics.char_count = static_cast<int>(length);

    for (size_t i = 0; i < length; ++i) {
        unsigned char c = static_cast<unsigned char>(text[i]);
        if (c == '\n') {
            metrics.line_count += 1;
            inWord = false;
        } else if (c == '{') {
            metrics.brace_balance += 1;
        } else if (c == '}') {
            metrics.brace_balance -= 1;
        } else if (c == '(') {
            metrics.paren_balance += 1;
        } else if (c == ')') {
            metrics.paren_balance -= 1;
        } else if (c == '[') {
            metrics.bracket_balance += 1;
        } else if (c == ']') {
            metrics.bracket_balance -= 1;
        }

        const bool isWordChar = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
            || (c >= '0' && c <= '9') || c == '_' || c >= 128;
        if (isWordChar) {
            if (!inWord) {
                metrics.word_count += 1;
                inWord = true;
            }
        } else {
            inWord = false;
        }
    }

    return metrics;
}
