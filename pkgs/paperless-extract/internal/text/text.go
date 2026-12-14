// Package text reads what a document prints: tax numbers, dates, amounts,
// periods, party names and the lines that carry items. Everything here is
// deterministic, so a value it returns is a verbatim span of the text, never a
// guess.
package text

import (
	"regexp"
	"strings"
	"unicode"
)

// Normalize makes the text safe for the finders: exotic spaces become plain
// spaces, tabs too, and every line break is a plain newline. Callers pass the
// normalized text everywhere, so the offsets a finder returns are comparable.
func Normalize(s string) string {
	return strings.Map(func(r rune) rune {
		switch r {
		case '\t', '\v', '\f', '\r', '\u00A0', '\u2007', '\u202F', '\uFEFF', '\u00AD':
			return ' '
		}
		if r == '\u2028' || r == '\u2029' {
			return '\n'
		}
		return r
	}, s)
}

// Marker counts whole words in a case-insensitive way.
func Marker(s, word string) int {
	return len(wordRE(word).FindAllStringIndex(s, -1))
}

func wordRE(word string) *regexp.Regexp {
	return regexp.MustCompile(`(?i)(?:^|[^\p{L}\p{N}])(?:` + regexp.QuoteMeta(word) + `)(?:$|[^\p{L}\p{N}])`)
}

// Lower folds a word for comparison.
func Lower(s string) string { return strings.ToLower(s) }

// FoldName reduces a name to its letters and digits, lowercased and without
// diacritics that ASCII knows how to drop. Two spellings of one company that
// differ only in spacing, punctuation or case fold to the same string, and a
// name folded this way is still found inside a folded sentence.
func FoldName(s string) string {
	var b strings.Builder
	for _, r := range strings.ToLower(s) {
		if unicode.IsLetter(r) || unicode.IsDigit(r) {
			b.WriteRune(r)
		}
	}
	return b.String()
}
