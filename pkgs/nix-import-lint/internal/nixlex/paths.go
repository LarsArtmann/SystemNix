package nixlex

import "strings"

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
	if l.peek(0) == '/' && (isPathChar(l.peek(1)) || l.peek(1) == '$' && l.peek(2) == '{') {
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
	for l.peek(0) == '.' {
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

// pathFrom consumes a path literal from start. An interpolation directly
// after a slash makes the path dynamic: it names a directory, never a file.
func (l *lexer) pathFrom(start Pos, absolute, dotted bool) {
	if absolute {
		l.advance()
	}
	if l.atInterpolation() {
		l.dynamicPath(start, absolute, dotted)
		return
	}
	for {
		for isPathChar(l.peek(0)) {
			l.advance()
		}
		if l.peek(0) == '/' && l.atInterpolationAt(1) {
			l.advance()
			l.dynamicPath(start, absolute, dotted)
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

// dynamicPath emits the static prefix of an interpolated path followed by
// its `${...}` part.
func (l *lexer) dynamicPath(start Pos, absolute, dotted bool) {
	cut := l.off
	l.interpolation()
	text := string(l.src[start.Offset:cut])
	l.raw(text)
	l.emit(Token{Kind: KindPath, Start: start, End: l.pos(), Text: text, Dynamic: true, Absolute: absolute, Dotted: dotted})
}

// advanceThrough consumes the source up to and including offset i and
// returns the text it consumed.
func (l *lexer) advanceThrough(i int) string {
	start := l.off
	for l.off <= i {
		l.advance()
	}
	return string(l.src[start:l.off])
}

func (l *lexer) atInterpolation() bool { return l.atInterpolationAt(0) }

func (l *lexer) atInterpolationAt(n int) bool { return l.peek(n) == '$' && l.peek(n+1) == '{' }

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
	l.raw(l.advanceThrough(i))
	return true
}

// lookupPath consumes an angle-bracket path such as <nixpkgs>.
func (l *lexer) lookupPath() bool {
	i := l.off + 1
	for i < len(l.src) && isPathChar(l.src[i]) {
		i++
	}
	if i == l.off+1 || i >= len(l.src) || l.src[i] != '>' {
		return false
	}
	l.raw(l.advanceThrough(i))
	return true
}

func watched(set map[string]struct{}, name string) bool {
	_, ok := set[name]
	return ok
}
