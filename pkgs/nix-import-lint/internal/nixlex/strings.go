package nixlex

import "strings"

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
	for l.off < len(l.src) && !closed {
		switch {
		case l.src[l.off] == '\'' && l.peek(1) == '\'':
			closed = l.indentedEscape(&lit)
		case l.src[l.off] == '$' && l.peek(1) == '{':
			parts = flush(parts, &lit)
			parts = append(parts, l.interpolation())
		default:
			lit.WriteByte(l.advance())
		}
	}
	parts = flush(parts, &lit)
	l.emit(Token{Kind: KindString, Start: start, End: l.pos(), Parts: parts, Prev: prev})
	if !closed {
		l.unsafe = append(l.unsafe, Problem{start, "indented string never closes"})
	}
}

// indentedEscape consumes a pair of quotes inside an indented string: an
// escape (three quotes, quote-quote-dollar, quote-quote-backslash) or the
// closing quotes. It reports whether the string is closed.
func (l *lexer) indentedEscape(lit *strings.Builder) (closed bool) {
	third := l.peek(2)
	if third != '\'' && third != '$' && third != '\\' {
		l.advance()
		l.advance()
		return true
	}
	for range 3 {
		l.advance()
	}
	switch third {
	case '\'':
		lit.WriteString("''")
	case '$':
		lit.WriteByte('$')
	case '\\':
		if l.off < len(l.src) {
			lit.WriteByte(unescape(l.advance()))
		}
	}
	return false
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
