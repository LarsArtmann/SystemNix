package refs

import (
	"path"
	"regexp"
	"strings"

	"github.com/larsartmann/systemnix/nix-import-lint/internal/nixlex"
)

var (
	rootPathPattern = regexp.MustCompile(`^(/[A-Za-z0-9._+-]+)+/?$`)
	bareNamePattern = regexp.MustCompile(`^[A-Za-z0-9._+-]+\.nix$`)
)

// rootPath says whether a string is nothing but an absolute-looking path:
// "/lib/ports.nix" or "/modules/nixos/services/". A sentence that merely
// contains a path ("port not registered in lib/ports.nix") is not one.
func rootPath(s string) bool { return rootPathPattern.MatchString(s) }

// bareName says whether a string is nothing but a ".nix" filename.
func bareName(s string) bool { return bareNamePattern.MatchString(s) }

// fromPath classifies a path literal. Only a dotted path counts: a bare
// "lib/ports.nix" is a lookup in the Nix search path, not a repository
// file.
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

// fromString classifies one string token: a literal, a string that starts
// with an interpolation naming base directories, or anything else.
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
