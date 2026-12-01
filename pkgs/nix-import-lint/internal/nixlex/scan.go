package nixlex

import "bytes"

// run consumes tokens to the end of the source or, when stopAtBrace is
// set, up to the `}` that closes the interpolation being lexed.
func (l *lexer) run(stopAtBrace bool) {
	depth := 0
	for l.off < len(l.src) {
		if stopAtBrace && l.src[l.off] == '}' && depth == 0 {
			l.advance()
			l.raw("}")
			return
		}
		depth += l.step()
	}
}

// step consumes one token and returns how it changes the brace depth.
func (l *lexer) step() int {
	switch c := l.src[l.off]; {
	case c == ' ' || c == '\t' || c == '\r' || c == '\n':
		l.advance()
	case c == '#':
		l.lineComment()
	case c == '"':
		l.doubleQuoted()
	case c == '\'' && l.peek(1) == '\'':
		l.indented()
	case c == '<' && l.lookupPath():
	case c == '{':
		l.operator()
		return 1
	case c == '}':
		l.operator()
		return -1
	case c == '.' && (l.peek(1) == '/' || l.peek(1) == '.' && l.peek(2) == '/'):
		l.dottedPath()
	case c == '/' && l.peek(1) == '*':
		l.blockComment()
	case c == '/' && isPathChar(l.peek(1)):
		l.pathFrom(l.pos(), true, true)
	case isLetter(c) || c == '_' || isDigit(c):
		l.word()
	default:
		l.operator()
	}
	return 0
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
