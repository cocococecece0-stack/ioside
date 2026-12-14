#pragma once

#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    int line_count;
    int char_count;
    int brace_balance;
    int paren_balance;
    int bracket_balance;
    int word_count;
} IIdeTextMetrics;

IIdeTextMetrics iide_analyze_text(const char* text, size_t length);

#ifdef __cplusplus
}
#endif
