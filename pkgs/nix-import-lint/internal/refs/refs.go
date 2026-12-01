// Package refs turns the tokens of one Nix file into references to other
// files of the repository, and the text of a script into the .nix paths it
// names.
//
// Nix offers several ways to name a file, and every one is read:
//
//   - a path literal: ./lib/x.nix, ../lib, foo/bar.nix
//   - a string joined onto the repository root: root + "/lib/x.nix",
//     "${root}/lib/x.nix"
//   - a string joined onto a bound directory: fixture = root + "/tests";
//     "${fixture}/sample.nix"
//   - an interpolated path whose last segment is computed at run time:
//     ../services/${file}. That one cannot name a single file, so it
//     records the directory, and the bare filename strings of the
//     repository supply the candidates.
package refs

import (
	"path"

	"github.com/larsartmann/systemnix/nix-import-lint/internal/nixlex"
)

// Kind says what a Ref points at.
type Kind uint8

const (
	// File references one existing file.
	File Kind = iota
	// Dir references one existing directory.
	Dir
	// DirDynamic references a directory through an interpolated last
	// segment: the file is chosen at run time.
	DirDynamic
	// Name is a bare ".nix" filename string, the usual argument of a
	// DirDynamic import.
	Name
	// Missing is a reference that is anchored to this repository and
	// names a path that does not exist.
	Missing
)

func (k Kind) String() string {
	switch k {
	case File:
		return "file"
	case Dir:
		return "directory"
	case DirDynamic:
		return "dynamic directory"
	case Name:
		return "filename"
	case Missing:
		return "missing"
	}
	return "unknown"
}

// Ref is one reference found in one file.
type Ref struct {
	Kind Kind
	Pos  nixlex.Pos
	Text string // as written
	To   string // repository-relative slash path, or a bare filename for Name
	Via  string // "path" for a path literal, "string" for anything built from strings
}

// Site is a readDir or listFilesRecursive call: a directory whose entries
// are chosen at run time.
type Site struct {
	Fn        string
	Pos       nixlex.Pos
	Dir       string // repository-relative; empty when the operand is not a static path
	Recursive bool
}

// Set is everything one file references.
type Set struct {
	Refs   []Ref
	Sites  []Site
	Tokens []nixlex.Token
}

// FS answers what exists in the repository, by repository-relative slash path.
type FS interface {
	Stat(rel string) (file, dir bool)
}

// Entry classifies one path of a MapFS.
type Entry struct {
	Dir bool
}

// MapFS is an FS backed by a map, for tests.
type MapFS map[string]Entry

// Stat implements FS.
func (m MapFS) Stat(rel string) (bool, bool) {
	e, ok := m[rel]
	return ok && !e.Dir, ok && e.Dir
}

// extractor is the state of one call to Extract: the file being read, the
// repository it lives in, the names that mean the repository root, and the
// directory bindings found so far (file-wide, not scope-aware).
type extractor struct {
	dir      string
	fs       FS
	aliases  []string
	via      string
	set      Set
	bindings map[string][]string
}

// Extract lists what the file at filePath (repository-relative) references.
// aliases are the expressions that evaluate to the repository root, such as
// root or inputs.self. Problems are the lexer's: while one exists the
// file's reference list is incomplete.
func Extract(filePath string, src []byte, aliases []string, fs FS) (Set, []nixlex.Problem) {
	toks, problems := nixlex.Lex(src, "readDir", "listFilesRecursive")
	x := &extractor{dir: path.Dir(filePath), fs: fs, aliases: aliases, bindings: map[string][]string{}}
	x.set.Tokens = toks
	x.bind(toks)
	for _, t := range toks {
		switch t.Kind {
		case nixlex.KindPath:
			x.via = "path"
			x.add(t.Start, x.fromPath(t)...)
		case nixlex.KindString:
			x.via = "string"
			x.add(t.Start, x.fromString(t)...)
		}
	}
	x.findSites(toks)
	return x.set, problems
}

func (x *extractor) add(pos nixlex.Pos, refs ...Ref) {
	for _, r := range refs {
		r.Pos = pos
		r.Via = x.via
		x.set.Refs = append(x.set.Refs, r)
	}
}
