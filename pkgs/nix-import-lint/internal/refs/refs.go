// Package refs turns the tokens of one Nix file into references to other
// files of the repository, and the text of a script into the .nix paths it
// names.
//
// Three reference kinds exist because Nix offers three ways to name a file:
// a path literal (./lib/x.nix), a string joined onto the flake root
// (root + "/lib/x.nix", "${root}/lib/x.nix") and an interpolated path whose
// last segment is computed at run time (../services/${file}). The third
// cannot name one file, so it records the directory and the bare filename
// strings of the repository supply the candidates.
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
	Via  string // "path" for a path literal, "string" for a string joined onto the root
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
	file    string
	dir     string
	fs      FS
	aliases []string
	via     string
	set     Set
}

// Extract lists what the file at filePath (repository-relative) references.
// aliases are the expressions that evaluate to the repository root, such as
// root or inputs.self. Problems are the lexer's: while one exists the
// file's reference list is incomplete.
func Extract(filePath string, src []byte, aliases []string, fs FS) (Set, []nixlex.Problem) {
	toks, problems := nixlex.Lex(src, "readDir", "listFilesRecursive")
	x := &extractor{file: filePath, dir: path.Dir(filePath), fs: fs, aliases: aliases}
	x.set.Tokens = toks
	for _, t := range toks {
		switch t.Kind {
		case nixlex.KindPath:
			x.via = "path"
			x.fromPath(t)
		case nixlex.KindString:
			x.via = "string"
			x.fromString(t)
		}
	}
	x.findSites(toks)
	return x.set, problems
}

func (x *extractor) fromPath(t nixlex.Token) {
	rel, inside := x.resolve(t.Text)
	if !inside {
		return
	}
	if t.Dynamic {
		x.add(DirDynamic, t.Start, t.Text, rel)
		return
	}
	if t.Absolute {
		return
	}
	file, dir := x.fs.Stat(rel)
	switch {
	case file:
		x.add(File, t.Start, t.Text, rel)
	case dir:
		x.add(Dir, t.Start, t.Text, rel)
	case t.Dotted:
		x.add(Missing, t.Start, t.Text, rel)
	}
}

func (x *extractor) fromString(t nixlex.Token) {
	parts := t.Parts
	if len(parts) == 0 {
		return
	}
	if !interpolated(parts) {
		x.literal(t, parts[0].Literal)
		return
	}
	lead := parts[0]
	switch {
	case !lead.IsInterp:
		if rootPath(lead.Literal) && strings.HasSuffix(lead.Literal, "/") {
			x.add(DirDynamic, t.Start, lead.Literal, path.Clean(strings.TrimPrefix(lead.Literal, "/")))
		}
	case x.alias(lead.Interp):
		x.tail(t, parts[1:], "")
	default:
		if base, ok := x.pathBase(lead.Tokens); ok {
			x.tail(t, parts[1:], base)
		}
	}
}

// literal classifies a string without interpolations. A string is only a
// repository path when it resolves; one that does not resolve is reported
// as Missing only when the tokens before it tie it to the repository root
// (root + "/x"), because a bare "/x" string may belong to any tree.
func (x *extractor) literal(t nixlex.Token, text string) {
	if !rootPath(text) {
		if bareName(text) {
			x.add(Name, t.Start, text, text)
		}
		return
	}
	rel := strings.TrimPrefix(text, "/")
	file, dir := x.fs.Stat(rel)
	switch {
	case file:
		x.add(File, t.Start, text, rel)
	case dir:
		x.add(Dir, t.Start, text, rel)
	case x.anchored(t.Prev):
		x.add(Missing, t.Start, text, rel)
	}
}

// tail handles the parts after a leading interpolation that names a base
// directory (the repository root for an alias, otherwise the directory of
// the interpolated path).
func (x *extractor) tail(t nixlex.Token, rest []nixlex.Part, base string) {
	if len(rest) == 0 {
		return
	}
	if !interpolated(rest) {
		x.staticTail(t, rest, base)
		return
	}
	if lead := rest[0]; !lead.IsInterp && strings.HasSuffix(lead.Literal, "/") {
		x.add(DirDynamic, t.Start, lead.Literal, path.Join(base, strings.TrimPrefix(lead.Literal, "/")))
	}
}

func (x *extractor) staticTail(t nixlex.Token, rest []nixlex.Part, base string) {
	var text strings.Builder
	for _, p := range rest {
		text.WriteString(p.Literal)
	}
	rel := path.Join(base, strings.TrimPrefix(text.String(), "/"))
	file, dir := x.fs.Stat(rel)
	switch {
	case file:
		x.add(File, t.Start, text.String(), rel)
	case dir:
		x.add(Dir, t.Start, text.String(), rel)
	default:
		x.add(Missing, t.Start, text.String(), rel)
	}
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

func (x *extractor) anchored(prev [2]string) bool { return prev[1] == "+" && x.alias(prev[0]) }

func (x *extractor) add(kind Kind, pos nixlex.Pos, text, to string) {
	x.set.Refs = append(x.set.Refs, Ref{Kind: kind, Pos: pos, Text: text, To: to, Via: x.via})
}

func interpolated(parts []nixlex.Part) bool {
	for _, p := range parts {
		if p.IsInterp {
			return true
		}
	}
	return false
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
