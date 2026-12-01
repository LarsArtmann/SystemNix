package refs

import (
	"slices"
	"strings"

	"github.com/larsartmann/systemnix/nix-import-lint/internal/nixlex"
)

// bases lists the directories an interpolation expression may evaluate to:
// the repository root for a root alias, the bound directories of a name.
func (x *extractor) bases(expr string) []string {
	if x.alias(expr) {
		return []string{""}
	}
	if bound, ok := x.bindings[expr]; ok {
		return bound
	}
	return nil
}

// concatBases lists the directories a `+` concatenation may hang off: the
// token before the `+` must be a root alias, a bound name or a path.
func (x *extractor) concatBases(prev [2]string) []string {
	if prev[1] != "+" {
		return nil
	}
	if bases := x.bases(prev[0]); len(bases) > 0 {
		return bases
	}
	if !strings.HasPrefix(prev[0], "./") && !strings.HasPrefix(prev[0], "../") {
		return nil
	}
	rel, inside := x.resolve(prev[0])
	if !inside {
		return nil
	}
	if _, dir := x.fs.Stat(rel); dir {
		return []string{rel}
	}
	return nil
}

// bind records every binding whose value is one directory path or one
// root-anchored directory string: `fixture = root + "/tests";` makes
// ${fixture} a known base. A file never becomes a base: a name bound to a
// module or a package is a value, not a directory.
func (x *extractor) bind(toks []nixlex.Token) {
	for i, t := range toks {
		if t.Kind != nixlex.KindBind || strings.Contains(t.Text, ".") {
			continue
		}
		value, ok := x.singleValue(toks[i+1:])
		if !ok {
			continue
		}
		var refs []Ref
		switch value.Kind {
		case nixlex.KindPath:
			refs = x.fromPath(value)
		case nixlex.KindString:
			x.via = "string"
			refs = x.fromString(value)
		}
		for _, r := range refs {
			if r.Kind == Dir {
				x.bindings[t.Text] = appendUnique(x.bindings[t.Text], r.To)
			}
		}
	}
}

// singleValue returns the value of a binding when it is exactly one path
// or string token (a `+` between the tokens still counts: root + "/x" is
// one string), ignoring the tokens nested inside a string.
func (x *extractor) singleValue(rest []nixlex.Token) (nixlex.Token, bool) {
	end := slices.IndexFunc(rest, func(t nixlex.Token) bool { return t.Kind == nixlex.KindOp && t.Text == ";" })
	if end < 0 {
		return nixlex.Token{}, false
	}
	var top []nixlex.Token
	for _, t := range rest[:end] {
		if t.Kind == nixlex.KindOp && t.Text == "+" {
			continue
		}
		nested := slices.ContainsFunc(top, func(s nixlex.Token) bool {
			return s.Kind == nixlex.KindString && s.Start.Offset < t.Start.Offset && t.Start.Offset < s.End.Offset
		})
		if !nested {
			top = append(top, t)
		}
	}
	if len(top) == 1 && (top[0].Kind == nixlex.KindPath || top[0].Kind == nixlex.KindString) {
		return top[0], true
	}
	return nixlex.Token{}, false
}

// alias says whether an expression is one of the names of the repository
// root.
func (x *extractor) alias(expr string) bool { return slices.Contains(x.aliases, expr) }

func appendUnique(list []string, value string) []string {
	if slices.Contains(list, value) {
		return list
	}
	return append(list, value)
}

// interpolated says whether any part of a string is an interpolation.
func interpolated(parts []nixlex.Part) bool {
	return slices.ContainsFunc(parts, func(p nixlex.Part) bool { return p.IsInterp })
}
