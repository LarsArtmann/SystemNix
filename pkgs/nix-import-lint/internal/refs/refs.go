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
	"slices"
	"strings"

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

func (x *extractor) fromPath(t nixlex.Token) []Ref {
	rel, inside := x.resolve(t.Text)
	if !inside {
		return nil
	}
	if t.Dynamic {
		return []Ref{{Kind: DirDynamic, Text: t.Text, To: rel}}
	}
	if t.Absolute {
		return nil
	}
	file, dir := x.fs.Stat(rel)
	switch {
	case file:
		return []Ref{{Kind: File, Text: t.Text, To: rel}}
	case dir:
		return []Ref{{Kind: Dir, Text: t.Text, To: rel}}
	case t.Dotted:
		return []Ref{{Kind: Missing, Text: t.Text, To: rel}}
	}
	return nil
}

func (x *extractor) fromString(t nixlex.Token) []Ref {
	parts := t.Parts
	if len(parts) == 0 {
		return nil
	}
	if !interpolated(parts) {
		return x.literal(t, parts[0].Literal)
	}
	lead := parts[0]
	switch {
	case !lead.IsInterp:
		if rootPath(lead.Literal) && strings.HasSuffix(lead.Literal, "/") {
			return []Ref{{Kind: DirDynamic, Text: lead.Literal, To: path.Clean(strings.TrimPrefix(lead.Literal, "/"))}}
		}
		return nil
	case len(x.bases(lead.Interp)) > 0:
		return x.tail(t, parts[1:], x.bases(lead.Interp))
	default:
		if base, ok := x.pathBase(lead.Tokens); ok {
			return x.tail(t, parts[1:], []string{base})
		}
		return nil
	}
}

// pathBase returns the directory of an interpolation that is exactly one
// path literal: "${./lib}/ports.nix".
func (x *extractor) pathBase(toks []nixlex.Token) (string, bool) {
	if len(toks) != 1 || toks[0].Kind != nixlex.KindPath || toks[0].Dynamic || toks[0].Absolute || !toks[0].Dotted {
		return "", false
	}
	rel, inside := x.resolve(toks[0].Text)
	if !inside {
		return "", false
	}
	_, dir := x.fs.Stat(rel)
	return rel, dir
}

// literal classifies a string without interpolations. A string is a
// repository path when it resolves below one of its bases: the repository
// root for root + "/x", a bound directory for dir + "/x", or nothing for a
// bare "/x", which may belong to any tree. A string that resolves below no
// base is reported as Missing only when a base exists.
func (x *extractor) literal(t nixlex.Token, text string) []Ref {
	if !rootPath(text) {
		if bareName(text) {
			return []Ref{{Kind: Name, Text: text, To: text}}
		}
		return nil
	}
	bases := x.concatBases(t.Prev)
	anchored := len(bases) > 0
	if !anchored {
		bases = []string{""}
	}
	name := strings.TrimPrefix(text, "/")
	refs := x.below(bases, name, t.Start, text)
	if anchored && len(refs) == 0 {
		return []Ref{{Kind: Missing, Text: text, To: path.Join(bases[0], name)}}
	}
	return refs
}

// tail handles the parts after a leading interpolation that names base
// directories (the repository root for an alias, the bound directories of
// a name, the directory of an interpolated path).
func (x *extractor) tail(t nixlex.Token, rest []nixlex.Part, bases []string) []Ref {
	if len(rest) == 0 {
		return nil
	}
	var text strings.Builder
	for _, p := range rest {
		text.WriteString(p.Literal)
	}
	if interpolated(rest) {
		if lead := rest[0]; !lead.IsInterp && strings.HasSuffix(lead.Literal, "/") {
			var out []Ref
			for _, base := range bases {
				out = append(out, Ref{Kind: DirDynamic, Text: lead.Literal, To: path.Join(base, strings.TrimPrefix(lead.Literal, "/"))})
			}
			return out
		}
		return nil
	}
	if len(bases) > 0 {
		name := strings.TrimPrefix(text.String(), "/")
		refs := x.below(bases, name, t.Start, text.String())
		if len(refs) == 0 {
			return []Ref{{Kind: Missing, Text: text.String(), To: path.Join(bases[0], name)}}
		}
		return refs
	}
	return nil
}

// below resolves name below every base that has it.
func (x *extractor) below(bases []string, name string, pos nixlex.Pos, text string) []Ref {
	var out []Ref
	for _, base := range bases {
		rel := path.Join(base, name)
		file, dir := x.fs.Stat(rel)
		switch {
		case file:
			out = append(out, Ref{Kind: File, Pos: pos, Text: text, To: rel})
		case dir:
			out = append(out, Ref{Kind: Dir, Pos: pos, Text: text, To: rel})
		}
	}
	return out
}

func interpolated(parts []nixlex.Part) bool {
	return slices.ContainsFunc(parts, func(p nixlex.Part) bool { return p.IsInterp })
}
