package refs

import (
	"path"
	"strings"

	"github.com/larsartmann/systemnix/nix-import-lint/internal/nixlex"
)

// findSites records every readDir or listFilesRecursive call together with
// its directory operand, when that operand is a static path or a
// root-anchored string.
func (x *extractor) findSites(toks []nixlex.Token) {
	for i, t := range toks {
		if t.Kind != nixlex.KindIdent || t.Text != "readDir" && t.Text != "listFilesRecursive" {
			continue
		}
		site := Site{Fn: t.Text, Pos: t.Start, Recursive: t.Text == "listFilesRecursive"}
		for _, u := range toks[i+1 : min(i+operandWindow, len(toks))] {
			if dir, ok := x.dirOperand(u); ok {
				site.Dir = dir
				break
			}
		}
		x.set.Sites = append(x.set.Sites, site)
	}
}

// operandWindow is how many tokens after the function name may hold the
// directory operand.
const operandWindow = 9

func (x *extractor) dirOperand(t nixlex.Token) (string, bool) {
	switch {
	case t.Kind == nixlex.KindPath && !t.Dynamic && !t.Absolute:
		return x.existingPath(t)
	case t.Kind == nixlex.KindString && len(t.Parts) > 0 && !t.Parts[0].IsInterp && rootPath(t.Parts[0].Literal):
		return x.existing(strings.TrimPrefix(t.Parts[0].Literal, "/"))
	}
	return "", false
}

// resolve makes text repository-relative to this file. inside is false for
// a path that climbs out of the repository.
func (x *extractor) resolve(text string) (rel string, inside bool) {
	rel = path.Clean(path.Join(x.dir, text))
	if rel == ".." || strings.HasPrefix(rel, "../") {
		return "", false
	}
	return rel, true
}

// existingPath resolves a relative path literal inside the repository and
// reports whether it names a directory. A dynamic or absolute path and one
// that climbs out resolve to nothing.
func (x *extractor) existingPath(t nixlex.Token) (string, bool) {
	if t.Kind != nixlex.KindPath || t.Dynamic || t.Absolute {
		return "", false
	}
	rel, inside := x.resolve(t.Text)
	if !inside {
		return "", false
	}
	return x.existing(rel)
}

// existing reports rel unchanged and whether it names a directory rather
// than a file or nothing at all.
func (x *extractor) existing(rel string) (string, bool) {
	_, dir := x.fs.Stat(rel)
	return rel, dir
}
