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
	"bytes"
	"sort"
	"strings"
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
	Dynamic bool // KindPath: an interpolation follows the path (./dir/${name})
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
	sort.SliceStable(l.toks, func(i, j int) bool { return l.toks[i].Start.Offset < l.toks[j].Start.Offset })
	return l.toks, l.unsafe
}

func (l *lexer) run(stopAtBrace bool) {
	depth := 0
	for l.off < len(l.src) {
		c := l.src[l.off]
		switch c {
		case ' ', '\t', '\r', '\n':
			l.advance()
		case '#':
			l.lineComment()
		case '"':
			l.doubleQuoted()
		case '\'':
			if l.peek(1) == '\'' {
				l.indented()
			} else {
				l.operator()
			}
		case '<':
			if !l.lookupPath() {
				l.operator()
			}
		case '}':
			if stopAtBrace && depth == 0 {
				l.advance()
				l.raw("}")
				return
			}
			depth--
			l.operator()
		case '{':
			depth++
			l.operator()
		case '.':
			if l.peek(1) == '/' || (l.peek(1) == '.' && l.peek(2) == '/') {
				l.dottedPath()
			} else {
				l.operator()
			}
		case '/':
			switch {
			case l.peek(1) == '*':
				l.blockComment()
			case isPathChar(l.peek(1)):
				l.pathFrom(l.pos(), true, true)
			default:
				l.operator()
			}
		default:
			if isLetter(c) || c == '_' || isDigit(c) {
				l.word()
			} else {
				l.operator()
			}
		}
	}
}

func (l *lexer) lineComment() {
	start := l.pos()
	l.advance()
	for l.off < len(l.src) && l.src[l.off] != '\n' {
		l.advance()
	}
	l.emit(Token{Kind: KindComment, Start: start, End: l.pos(), Text: string(l.src[start.Offset+1 : l.off]), Line: true})
}

func (l *lexer) blockComment() {
	start := l.pos()
	l.advance()
	l.advance()
	depth := 1
	for l.off < len(l.src) && depth > 0 {
		switch {
		case l.src[l.off] == '/' && l.peek(1) == '*':
			l.advance()
			l.advance()
			depth++
		case l.src[l.off] == '*' && l.peek(1) == '/':
			l.advance()
			l.advance()
			depth--
		default:
			l.advance()
		}
	}
	text := string(l.src[start.Offset+2 : max(start.Offset+2, l.off-2)])
	l.emit(Token{Kind: KindComment, Start: start, End: l.pos(), Text: text})
	if depth > 0 {
		l.unsafe = append(l.unsafe, Problem{start, "block comment never closes"})
	}
}

func (l *lexer) doubleQuoted() {
	start, prev := l.pos(), l.trail
	l.advance()
	var lit strings.Builder
	var parts []Part
	closed := false
	for l.off < len(l.src) {
		c := l.src[l.off]
		switch {
		case c == '"':
			l.advance()
			closed = true
		case c == '\\' && l.off+1 < len(l.src):
			l.advance()
			lit.WriteByte(unescape(l.advance()))
		case c == '$' && l.peek(1) == '{':
			parts = flush(parts, &lit)
			parts = append(parts, l.interpolation())
		default:
			lit.WriteByte(l.advance())
		}
		if closed {
			break
		}
	}
	parts = flush(parts, &lit)
	l.emit(Token{Kind: KindString, Start: start, End: l.pos(), Parts: parts, Prev: prev})
	if !closed {
		l.unsafe = append(l.unsafe, Problem{start, "double-quoted string never closes"})
	}
}

func (l *lexer) indented() {
	start, prev := l.pos(), l.trail
	l.advance()
	l.advance()
	var lit strings.Builder
	var parts []Part
	closed := false
	for l.off < len(l.src) {
		if l.src[l.off] == '\'' && l.peek(1) == '\'' {
			switch l.peek(2) {
			case '\'':
				l.advance()
				l.advance()
				l.advance()
				lit.WriteString("''")
			case '$':
				l.advance()
				l.advance()
				l.advance()
				lit.WriteByte('$')
			case '\\':
				l.advance()
				l.advance()
				l.advance()
				if l.off < len(l.src) {
					lit.WriteByte(unescape(l.advance()))
				}
			default:
				l.advance()
				l.advance()
				closed = true
			}
			if closed {
				break
			}
			continue
		}
		if l.src[l.off] == '$' && l.peek(1) == '{' {
			parts = flush(parts, &lit)
			parts = append(parts, l.interpolation())
			continue
		}
		lit.WriteByte(l.advance())
	}
	parts = flush(parts, &lit)
	l.emit(Token{Kind: KindString, Start: start, End: l.pos(), Parts: parts, Prev: prev})
	if !closed {
		l.unsafe = append(l.unsafe, Problem{start, "indented string never closes"})
	}
}

// interpolation consumes `${`, lexes the expression up to its matching `}`
// and returns it as one part. Tokens inside the expression are emitted into
// the main stream as well, so nested strings and paths are not lost.
func (l *lexer) interpolation() Part {
	mark, count := l.off, len(l.toks)
	l.advance()
	l.advance()
	l.run(true)
	end := max(mark+2, l.off-1)
	return Part{
		Interp:   strings.TrimSpace(string(l.src[mark+2 : end])),
		IsInterp: true,
		Tokens:   l.toks[count:len(l.toks):len(l.toks)],
	}
}

func (l *lexer) dottedPath() {
	start := l.pos()
	l.advance()
	if l.src[l.off] == '.' {
		l.advance()
	}
	l.advance()
	l.pathFrom(start, false, true)
}

func (l *lexer) word() {
	start := l.pos()
	if l.uri() {
		return
	}
	l.identifier()
	if l.peek(0) == '/' && (isPathChar(l.peek(1)) || (l.peek(1) == '$' && l.peek(2) == '{')) {
		l.pathFrom(start, false, false)
		return
	}
	text := string(l.src[start.Offset:l.off])
	l.raw(text)
	if last := text[strings.LastIndexByte(text, '.')+1:]; watched(l.watch, last) {
		l.emit(Token{Kind: KindIdent, Start: start, End: l.pos(), Text: last})
	}
	if l.assigns() {
		l.emit(Token{Kind: KindBind, Start: start, End: l.pos(), Text: text})
	}
}

// assigns reports whether the identifier just consumed is followed by a
// single `=`, which makes it the name of a binding or attribute.
func (l *lexer) assigns() bool {
	i := 0
	for c := l.peek(i); c == ' ' || c == '\t' || c == '\n' || c == '\r'; c = l.peek(i) {
		i++
	}
	return l.peek(i) == '=' && l.peek(i+1) != '='
}

// identifier consumes `name`, `name'` and dotted selections such as
// inputs.self or builtins.readDir as one word.
func (l *lexer) identifier() {
	for isIdentChar(l.peek(0)) {
		l.advance()
	}
	for {
		if l.peek(0) != '.' {
			return
		}
		i := 1
		for isIdentChar(l.peek(i)) {
			i++
		}
		if i == 1 {
			return
		}
		for i > 0 {
			l.advance()
			i--
		}
	}
}

func (l *lexer) pathFrom(start Pos, absolute, dotted bool) {
	if absolute {
		l.advance()
	}
	for {
		for isPathChar(l.peek(0)) {
			l.advance()
		}
		if l.peek(0) == '/' && l.peek(1) == '$' && l.peek(2) == '{' {
			l.advance()
			cut := l.off
			l.interpolation()
			l.raw(string(l.src[start.Offset:cut]))
			l.emit(Token{Kind: KindPath, Start: start, End: l.pos(), Text: string(l.src[start.Offset:cut]), Dynamic: true, Absolute: absolute, Dotted: dotted})
			return
		}
		if l.peek(0) == '/' {
			l.advance()
			continue
		}
		break
	}
	text := string(l.src[start.Offset:l.off])
	l.raw(text)
	l.emit(Token{Kind: KindPath, Start: start, End: l.pos(), Text: text, Absolute: absolute, Dotted: dotted})
}

func (l *lexer) uri() bool {
	if !isLetter(l.src[l.off]) {
		return false
	}
	i := l.off + 1
	for i < len(l.src) && (isLetter(l.src[i]) || isDigit(l.src[i]) || l.src[i] == '+' || l.src[i] == '-' || l.src[i] == '.') {
		i++
	}
	if i >= len(l.src) || l.src[i] != ':' || i+1 >= len(l.src) || !isURIChar(l.src[i+1]) {
		return false
	}
	for i+1 < len(l.src) && isURIChar(l.src[i+1]) {
		i++
	}
	start := l.off
	for l.off <= i {
		l.advance()
	}
	l.raw(string(l.src[start:l.off]))
	return true
}

func (l *lexer) lookupPath() bool {
	i := l.off + 1
	for i < len(l.src) && isPathChar(l.src[i]) {
		i++
	}
	if i == l.off+1 || i >= len(l.src) || l.src[i] != '>' {
		return false
	}
	start := l.off
	for l.off <= i {
		l.advance()
	}
	l.raw(string(l.src[start:l.off]))
	return true
}

var multiCharOps = []string{"...", "->", "//", "++", "==", "!=", "<=", ">=", "&&", "||"}

func (l *lexer) operator() {
	start := l.pos()
	text := string(l.src[l.off : l.off+1])
	for _, op := range multiCharOps {
		if bytes.HasPrefix(l.src[l.off:], []byte(op)) {
			text = op
			break
		}
	}
	for range text {
		l.advance()
	}
	l.raw(text)
	if text == "{" || text == "}" || text == "+" || text == ";" {
		l.emit(Token{Kind: KindOp, Start: start, End: l.pos(), Text: text})
	}
}

func flush(parts []Part, lit *strings.Builder) []Part {
	if lit.Len() == 0 {
		return parts
	}
	parts = append(parts, Part{Literal: lit.String()})
	lit.Reset()
	return parts
}

func unescape(c byte) byte {
	switch c {
	case 'n':
		return '\n'
	case 't':
		return '\t'
	case 'r':
		return '\r'
	}
	return c
}

func (l *lexer) advance() byte {
	c := l.src[l.off]
	l.off++
	if c == '\n' {
		l.line++
		l.col = 1
	} else {
		l.col++
	}
	return c
}

func (l *lexer) peek(n int) byte {
	if l.off+n >= len(l.src) {
		return 0
	}
	return l.src[l.off+n]
}

func (l *lexer) pos() Pos { return Pos{Offset: l.off, Line: l.line, Col: l.col} }

func (l *lexer) raw(text string) {
	l.trail[0], l.trail[1] = l.trail[1], text
}

func (l *lexer) emit(t Token) { l.toks = append(l.toks, t) }

func isLetter(c byte) bool { return c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' }
func isDigit(c byte) bool  { return c >= '0' && c <= '9' }

func watched(set map[string]struct{}, name string) bool {
	_, ok := set[name]
	return ok
}

func isPathChar(c byte) bool {
	return isLetter(c) || isDigit(c) || c == '.' || c == '_' || c == '-' || c == '+'
}

func isIdentChar(c byte) bool { return isPathChar(c) || c == '\'' }

func isURIChar(c byte) bool {
	switch c {
	case '%', '/', '?', ':', '@', '&', '=', '$', ',', '!', '~', '*', '\'':
		return true
	}
	return isPathChar(c)
}
