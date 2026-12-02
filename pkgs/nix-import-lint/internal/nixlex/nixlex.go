// Package nixlex tokenizes Nix source just far enough to tell code from
// prose. It yields every path literal, string literal and comment with its
// position and skips everything else the way the Nix evaluator does.
//
// That distinction is the whole point: a `#` inside a string is not a
// comment, a `./x.nix` inside a comment or an indented string is text
// rather than a path, and `github:owner/repo.nix` is a URI. A plain text
// scan gets all three wrong, and each wrong answer either hides a dead file
// or reports a live one.
package nixlex

import (
	"cmp"
	"slices"
)

// Kind says what a Token is.
type Kind uint8

const (
	// KindComment is a `#` line comment or a `/* */` block comment.
	KindComment Kind = iota + 1
	// KindPath is a path literal such as ./lib/x.nix, ../lib or foo/bar.
	KindPath
	// KindString is a "..." or ''...'' string with its literal and
	// interpolated parts.
	KindString
	// KindIdent is an identifier the caller asked to watch.
	KindIdent
	// KindBind is an identifier directly followed by `=`: the name of a
	// let binding or attribute being defined.
	KindBind
	// KindOp is one of the few operators callers need: `{`, `}`, `+`, `;`.
	KindOp
)

// Pos is a byte offset with its 1-based line and column.
type Pos struct {
	Offset int
	Line   int
	Col    int
}

// Part is one piece of a string: either decoded literal text or the source
// text of one `${ ... }` interpolation with the tokens lexed inside it.
type Part struct {
	Literal  string
	Interp   string
	IsInterp bool
	Tokens   []Token
}

// Token is one lexed item.
type Token struct {
	Kind    Kind
	Start   Pos
	End     Pos
	Text    string
	Line    bool // KindComment: a `#` comment rather than a block comment
	Dynamic bool // KindPath: an interpolation follows the path (./dir/${name}, ./${name})
	// Absolute is a path written with a leading slash: a filesystem path,
	// never relative to the repository.
	Absolute bool
	// Dotted is a path written with a ./ or ../ prefix, so it is explicitly
	// relative to the file. foo/bar is a path too, but Nix resolves it
	// against the working directory, which flakes forbid.
	Dotted bool
	Parts  []Part    // KindString
	Prev   [2]string // raw text of the two identifiers/operators before this token, oldest first
}

// Problem is a construct the lexer could not close; the file's verdict is
// unproven while one exists.
type Problem struct {
	Pos  Pos
	Text string
}

type lexer struct {
	src    []byte
	off    int
	line   int
	col    int
	toks   []Token
	watch  map[string]struct{}
	trail  [2]string
	unsafe []Problem
}

// Lex tokenizes src. Identifiers listed in watch are emitted as KindIdent;
// every other identifier is skipped. Tokens are sorted by position.
func Lex(src []byte, watch ...string) ([]Token, []Problem) {
	l := &lexer{src: src, line: 1, col: 1, watch: make(map[string]struct{}, len(watch))}
	for _, name := range watch {
		l.watch[name] = struct{}{}
	}
	l.run(false)
	slices.SortStableFunc(l.toks, func(a, b Token) int { return cmp.Compare(a.Start.Offset, b.Start.Offset) })
	return l.toks, l.unsafe
}
