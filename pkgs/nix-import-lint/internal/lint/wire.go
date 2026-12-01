package lint

import (
	"fmt"
	"path"
	"slices"
	"strings"

	"github.com/larsartmann/systemnix/nix-import-lint/internal/config"
	"github.com/larsartmann/systemnix/nix-import-lint/internal/declaration"
	"github.com/larsartmann/systemnix/nix-import-lint/internal/finding"
	"github.com/larsartmann/systemnix/nix-import-lint/internal/glob"
	"github.com/larsartmann/systemnix/nix-import-lint/internal/nixlex"
	"github.com/larsartmann/systemnix/nix-import-lint/internal/refs"
)

// extract reads every .nix file once. A file whose reference list cannot
// be built makes the whole run an error: a verdict over the other files
// would rest on an unknown.
func (a *analysis) extract() error {
	var unreadable []string
	for _, f := range a.inv.Files {
		src, err := a.inv.Read(f.Path)
		if err != nil {
			unreadable = append(unreadable, fmt.Sprintf("%s: %v", f.Path, err))
			continue
		}
		set, problems := refs.Extract(f.Path, src, a.cfg.RootAliases, a.inv)
		if len(problems) > 0 {
			unreadable = append(unreadable, fmt.Sprintf("%s:%d: %s", f.Path, problems[0].Pos.Line, problems[0].Text))
			continue
		}
		a.sets[f.Path] = set
		a.decls[f.Path] = declaration.Find(f.Path, set.Tokens, a.now)
	}
	if len(unreadable) > 0 {
		return fmt.Errorf("the reference list of %d file(s) is unknown, so no verdict is possible:\n%s", len(unreadable), strings.Join(unreadable, "\n"))
	}
	return nil
}

// wire connects every reference, script mention and discovery rule, then
// marks what an entrypoint reaches.
func (a *analysis) wire() error {
	a.wireReferences()
	if err := a.wireScripts(); err != nil {
		return err
	}
	a.wireDiscovery()
	a.used = a.graph.Reachable(append(slices.Clone(a.cfg.Entrypoints), a.scriptRoots...))
	return nil
}

func (a *analysis) wireReferences() {
	for _, f := range a.inv.Files {
		for _, r := range a.sets[f.Path].Refs {
			a.wireRef(f.Path, r)
		}
	}
	a.wireDynamic()
}

// wireRef turns one reference into a graph edge, a dangling-reference
// finding, or a recorded candidate for a dynamic import.
func (a *analysis) wireRef(file string, r refs.Ref) {
	switch r.Kind {
	case refs.File:
		if a.inv.IsNix(r.To) {
			a.graph.Add(file, r.To, r.Pos, r.Via)
		}
	case refs.Dir:
		if target := r.To + "/default.nix"; a.inv.IsNix(target) {
			a.graph.Add(file, target, r.Pos, "directory import of "+r.To)
		}
	case refs.DirDynamic:
		a.dynamic[r.To] = append(a.dynamic[r.To], dynamicRef{file: file, pos: r.Pos, text: r.Text})
	case refs.Name:
		a.names[r.To] = true
	case refs.Missing:
		a.findings = append(a.findings, finding.New(finding.DanglingReference, file, r.Pos.Line, r.Pos.Col,
			"references "+r.To+", which does not exist", "restore the file, or update or remove the reference", "as written: "+r.Text))
	}
}

// wireDynamic connects each dynamic directory import to the files whose
// names appear as string literals: the filename is the second signal a
// dynamic import needs before it counts.
func (a *analysis) wireDynamic() {
	for dirRef, list := range a.dynamic {
		for name := range a.names {
			target := path.Join(dirRef, name)
			if !a.inv.IsNix(target) {
				continue
			}
			for _, d := range list {
				a.graph.Add(d.file, target, d.pos, fmt.Sprintf("dynamic import of a file named %q", name))
			}
		}
	}
}

// wireScripts makes every .nix file a configured script names a root: a
// script that evaluates or copies a file is a legitimate consumer, and
// this reading cannot tell which script line is an import.
func (a *analysis) wireScripts() error {
	for _, s := range a.inv.Scripts {
		src, err := a.inv.Read(s)
		if err != nil {
			return fmt.Errorf("%s: %w", s, err)
		}
		for _, target := range refs.ScriptRefs(string(src), a.inv.IsNix) {
			a.graph.Add("", target, nixlex.Pos{}, "named by "+s)
			a.scriptRoots = append(a.scriptRoots, target)
			a.scriptMentions[target] = append(a.scriptMentions[target], s)
			a.stats.ScriptReferences++
		}
	}
	return nil
}

// wireDiscovery adds an edge from the declaring file to every file a
// discovery rule covers, after checking that the code still backs it.
func (a *analysis) wireDiscovery() {
	for _, rule := range a.cfg.Discovery {
		files := a.discoveredFiles(rule)
		a.checkDiscovery(rule, files)
		for _, f := range files {
			a.graph.Add(rule.DeclaredIn, f, nixlex.Pos{}, "discovery rule for "+rule.Dir)
		}
		a.stats.Discovered += len(files)
	}
}

// discoveredFiles lists the .nix files directly in the rule's directory
// that its exclusions do not match.
func (a *analysis) discoveredFiles(rule config.Discovery) []string {
	var out []string
	prefix := rule.Dir + "/"
	for _, f := range a.inv.Files {
		name, ok := strings.CutPrefix(f.Path, prefix)
		if !ok || strings.Contains(name, "/") {
			continue
		}
		if excluded, _ := glob.MatchAny(rule.Exclude, name); !excluded {
			out = append(out, f.Path)
		}
	}
	return out
}

// checkDiscovery refuses a rule the code no longer backs: the declared
// file must name the directory, must still enumerate a directory, and
// every exclusion must appear there as a string literal.
func (a *analysis) checkDiscovery(rule config.Discovery, files []string) {
	var problems []string
	if _, isDir := a.inv.Stat(rule.Dir); !isDir {
		problems = append(problems, "directory "+rule.Dir+" does not exist")
	}
	if !a.inv.IsNix(rule.DeclaredIn) {
		problems = append(problems, rule.DeclaredIn+" is not a .nix file of this repository")
	} else {
		problems = append(problems, a.discoveryEvidence(rule)...)
	}
	if len(files) == 0 {
		problems = append(problems, "the rule imports no file")
	}
	for _, p := range problems {
		a.findings = append(a.findings, finding.New(finding.DiscoveryStale, a.cfgName, 0, 0,
			"discovery rule for "+rule.Dir+": "+p, "update or remove the rule so it matches the code"))
	}
}

func (a *analysis) discoveryEvidence(rule config.Discovery) []string {
	set := a.sets[rule.DeclaredIn]
	var problems []string
	if !namesDirectory(set, rule.Dir) {
		problems = append(problems, rule.DeclaredIn+" never names "+rule.Dir+" as a path")
	}
	if len(set.Sites) == 0 {
		problems = append(problems, rule.DeclaredIn+" calls neither readDir nor listFilesRecursive")
	}
	for _, pattern := range rule.Exclude {
		if prefix, _, _ := strings.Cut(pattern, "*"); !hasStringLiteral(set.Tokens, prefix) {
			problems = append(problems, fmt.Sprintf("exclusion %q has no evidence: no string literal %q in %s", pattern, prefix, rule.DeclaredIn))
		}
	}
	return problems
}

// namesDirectory says whether the file names dir as a path. A reference
// to a directory that no longer exists still names it: the missing
// directory is its own finding.
func namesDirectory(set refs.Set, dir string) bool {
	for _, r := range set.Refs {
		if r.To == dir && (r.Kind == refs.Dir || r.Kind == refs.File || r.Kind == refs.Missing) {
			return true
		}
	}
	return false
}

func hasStringLiteral(toks []nixlex.Token, text string) bool {
	for _, t := range toks {
		if t.Kind == nixlex.KindString && len(t.Parts) == 1 && !t.Parts[0].IsInterp && t.Parts[0].Literal == text {
			return true
		}
	}
	return false
}

func covers(s refs.Site, dir string) bool {
	return s.Dir == dir || s.Recursive && strings.HasPrefix(dir+"/", s.Dir+"/")
}
