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
	"regexp"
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

// bases lists the directories an interpolation expression may evaluate to.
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

const operandWindow = 9

func (x *extractor) dirOperand(t nixlex.Token) (string, bool) {
	var rel string
	switch {
	case t.Kind == nixlex.KindPath && !t.Dynamic && !t.Absolute:
		var inside bool
		if rel, inside = x.resolve(t.Text); !inside {
			return "", false
		}
	case t.Kind == nixlex.KindString && len(t.Parts) > 0 && !t.Parts[0].IsInterp && rootPath(t.Parts[0].Literal):
		rel = strings.TrimPrefix(t.Parts[0].Literal, "/")
	default:
		return "", false
	}
	_, dir := x.fs.Stat(rel)
	return rel, dir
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

func (x *extractor) alias(expr string) bool { return slices.Contains(x.aliases, expr) }

func (x *extractor) add(pos nixlex.Pos, refs ...Ref) {
	for _, r := range refs {
		r.Pos = pos
		r.Via = x.via
		x.set.Refs = append(x.set.Refs, r)
	}
}

func appendUnique(list []string, value string) []string {
	if slices.Contains(list, value) {
		return list
	}
	return append(list, value)
}

func interpolated(parts []nixlex.Part) bool {
	return slices.ContainsFunc(parts, func(p nixlex.Part) bool { return p.IsInterp })
}

var (
	rootPathPattern = regexp.MustCompile(`^(/[A-Za-z0-9._+-]+)+/?$`)
	bareNamePattern = regexp.MustCompile(`^[A-Za-z0-9._+-]+\.nix$`)
)

// rootPath says whether a string is nothing but an absolute-looking path:
// "/lib/ports.nix" or "/modules/nixos/services/". A sentence that merely
// contains a path ("port not registered in lib/ports.nix") is not one.
func rootPath(s string) bool { return rootPathPattern.MatchString(s) }

func bareName(s string) bool { return bareNamePattern.MatchString(s) }

var scriptToken = regexp.MustCompile(`[A-Za-z0-9_./@%+-]+\.nix\b`)

// ScriptRefs lists the repository .nix files a non-Nix file names. Scripts
// spell paths with arbitrary prefixes ($root/lib/x.nix, ${repo}/lib/x.nix),
// so every suffix starting at a slash boundary is tried until one names a
// file. isFile answers for repository-relative slash paths.
func ScriptRefs(text string, isFile func(string) bool) []string {
	var out []string
	for _, token := range scriptToken.FindAllString(text, -1) {
		for rest := token; ; {
			if isFile(rest) {
				out = append(out, rest)
				break
			}
			cut := strings.IndexByte(rest, '/')
			if cut < 0 {
				break
			}
			rest = rest[cut+1:]
		}
	}
	return out
}
