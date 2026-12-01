// Package lint runs the analysis: it reads every .nix file of the
// repository, wires the reference graph, and judges each file against it.
//
// A file is used when an entrypoint reaches it: through a path or root
// string, through the default.nix of an imported directory, through a
// dynamic import whose filename appears as a string literal, through a
// declared discovery rule, or because a script names it. Every file that
// is not used must carry a complete intentional-orphan declaration.
package lint

import (
	"fmt"
	"path"
	"slices"
	"strings"
	"time"

	"github.com/larsartmann/systemnix/nix-import-lint/internal/config"
	"github.com/larsartmann/systemnix/nix-import-lint/internal/declaration"
	"github.com/larsartmann/systemnix/nix-import-lint/internal/finding"
	"github.com/larsartmann/systemnix/nix-import-lint/internal/glob"
	"github.com/larsartmann/systemnix/nix-import-lint/internal/inventory"
	"github.com/larsartmann/systemnix/nix-import-lint/internal/nixlex"
	"github.com/larsartmann/systemnix/nix-import-lint/internal/reach"
	"github.com/larsartmann/systemnix/nix-import-lint/internal/refs"
)

// Options configures one run.
type Options struct {
	Root   string
	Config config.Config
	// ConfigName is how the configuration file is named in findings
	// about it.
	ConfigName string
	Now        time.Time
}

// Result is the report plus what explains it.
type Result struct {
	Report finding.Report
	a      *analysis
}

type dynamicRef struct {
	file string
	pos  nixlex.Pos
	text string
}

type analysis struct {
	cfg         config.Config
	cfgName     string
	now         time.Time
	inv         *inventory.Inventory
	sets        map[string]refs.Set
	decls       map[string][]declaration.Declaration
	graph       *reach.Graph
	used        map[string]bool
	names       map[string]bool
	dynamic     map[string][]dynamicRef
	scriptRoots []string
	findings    []finding.Finding
	intentional []finding.IntentionalOrphan
	stats       finding.Summary
	discovered  int
}

// Run analyses the repository and never reports a verdict on an input it
// could not read: an unreadable or unlexable file, a missing entrypoint or
// an empty file set is an error.
func Run(opts Options) (*Result, error) {
	inv, err := inventory.Load(opts.Root, opts.Config.Exclude, opts.Config.ScriptGlobs)
	if err != nil {
		return nil, err
	}
	if len(inv.Files) == 0 {
		return nil, fmt.Errorf("no .nix files under %s: is this the repository root?", opts.Root)
	}
	for _, e := range opts.Config.Entrypoints {
		if !inv.IsNix(e) {
			return nil, fmt.Errorf("entrypoint %s is not a .nix file under %s", e, opts.Root)
		}
	}
	a := &analysis{
		cfg: opts.Config, cfgName: opts.ConfigName, now: opts.Now, inv: inv,
		sets: map[string]refs.Set{}, decls: map[string][]declaration.Declaration{},
		graph: reach.New(), names: map[string]bool{}, dynamic: map[string][]dynamicRef{},
	}
	if err := a.extract(); err != nil {
		return nil, err
	}
	a.wireReferences()
	if err := a.wireScripts(); err != nil {
		return nil, err
	}
	a.wireDiscovery()
	a.used = a.graph.Reachable(append(slices.Clone(opts.Config.Entrypoints), a.scriptRoots...))
	a.judge()
	finding.Sort(a.findings)
	return &Result{Report: a.report(), a: a}, nil
}

// Explain returns why path is used or unused, one line per reason.
func (r *Result) Explain(path string) ([]string, error) {
	a := r.analysis()
	if a == nil {
		return nil, fmt.Errorf("the result carries no analysis")
	}
	if !a.inv.IsNix(path) {
		return nil, fmt.Errorf("%s is not a .nix file of this repository", path)
	}
	status := "UNUSED: nothing reaches it from an entrypoint"
	if a.used[path] {
		status = "used"
	}
	lines := []string{path + ": " + status}
	importers := a.graph.Importers(path)
	if len(importers) == 0 {
		lines = append(lines, "  nothing references it")
	}
	for _, e := range importers {
		lines = append(lines, fmt.Sprintf("  used by %s (%s)", source(e), e.How))
	}
	for _, d := range a.dynamic[dir(path)] {
		lines = append(lines, fmt.Sprintf("  %s:%d imports a file of %s dynamically (%s)", d.file, d.pos.Line, dir(path), d.text))
	}
	for _, e := range a.graph.Uses(path) {
		lines = append(lines, fmt.Sprintf("  uses %s (%s)", e.To, e.How))
	}
	return lines, nil
}

// Used reports whether an entrypoint reaches path.
func (r *Result) Used(path string) bool {
	a := r.analysis()
	return a != nil && a.used[path]
}

// CensusRow is one .nix file with every reason it is used.
type CensusRow struct {
	Path    string
	Used    bool
	Reasons []string
}

// Census lists every .nix file with the source and kind of each incoming
// edge. It is how a reader audits the linter itself: a file that is used
// only through a script mention, a dynamic import or a discovery rule is
// a file the static reading knows little about.
func (r *Result) Census() []CensusRow {
	a := r.analysis()
	if a == nil {
		return nil
	}
	var rows []CensusRow
	for _, f := range a.inv.Files {
		row := CensusRow{Path: f.Path, Used: a.used[f.Path]}
		for _, e := range a.graph.Importers(f.Path) {
			row.Reasons = append(row.Reasons, source(e)+" ("+e.How+")")
		}
		slices.Sort(row.Reasons)
		rows = append(rows, row)
	}
	return rows
}

// analysis returns what explains the report, or nil for a Result that
// was not produced by Run.
func (r *Result) analysis() *analysis { return r.a }

func (a *analysis) report() finding.Report {
	report := finding.Report{
		Tool: "nix-import-lint", Version: finding.Version, OK: len(a.findings) == 0,
		Summary: a.stats, Findings: a.findings, Intentional: a.intentional,
	}
	return report
}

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

func (a *analysis) wireReferences() {
	for _, f := range a.inv.Files {
		for _, r := range a.sets[f.Path].Refs {
			a.wireRef(f.Path, r)
		}
	}
	a.wireDynamic()
}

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

func (a *analysis) wireScripts() error {
	for _, s := range a.inv.Scripts {
		src, err := a.inv.Read(s)
		if err != nil {
			return fmt.Errorf("%s: %w", s, err)
		}
		for _, target := range refs.ScriptRefs(string(src), a.inv.IsNix) {
			a.graph.Add("", target, nixlex.Pos{}, "named by "+s)
			a.scriptRoots = append(a.scriptRoots, target)
			a.stats.ScriptReferences++
		}
	}
	return nil
}

func (a *analysis) wireDiscovery() {
	for _, rule := range a.cfg.Discovery {
		files := a.discoveredFiles(rule)
		a.checkDiscovery(rule, files)
		for _, f := range files {
			a.graph.Add(rule.DeclaredIn, f, nixlex.Pos{}, "discovery rule for "+rule.Dir)
		}
		a.discovered += len(files)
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

// checkDiscovery refuses a rule the code no longer backs: the declared file
// must name the directory, must still enumerate a directory, and every
// exclusion must appear there as a string literal.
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

func (a *analysis) judge() {
	a.stats.Files = len(a.inv.Files)
	for _, f := range a.inv.Files {
		used := a.used[f.Path]
		if used {
			a.stats.Used++
		}
		a.judgeDeclarations(f, used)
		if !used && len(a.decls[f.Path]) == 0 {
			a.stats.Orphans++
			a.orphan(f.Path)
		}
		if f.Untracked {
			a.findings = append(a.findings, finding.New(finding.UntrackedFile, f.Path, 0, 0,
				"the file is on disk but not in the git index", "git add the file: a flake evaluates its tracked files only, so an untracked .nix file is invisible to every eval and build"))
		}
	}
}

func (a *analysis) judgeDeclarations(f inventory.File, used bool) {
	decls := a.decls[f.Path]
	if len(decls) > 1 {
		a.findings = append(a.findings, finding.New(finding.DeclarationInvalid, f.Path, decls[1].Line, 1,
			fmt.Sprintf("the file carries %d intentional-orphan declarations; one is enough", len(decls)), "delete every declaration but the first"))
	}
	if len(decls) == 0 {
		return
	}
	d := decls[0]
	switch {
	case used:
		a.findings = append(a.findings, finding.New(finding.DeclarationStale, f.Path, d.Line, 1,
			"the file declares itself an intentional orphan, but something uses it", "delete the declaration", a.usage(f.Path)...))
	case d.Status() == declaration.Invalid:
		a.stats.Orphans++
		a.findings = append(a.findings, finding.New(finding.DeclarationInvalid, f.Path, d.Line, 1,
			"the file is an orphan and its declaration does not say enough", "complete the declaration: every field must state a fact a reader can check", d.Problems...))
	case d.Status() == declaration.Expired:
		a.stats.Orphans++
		a.findings = append(a.findings, finding.New(finding.DeclarationExpired, f.Path, d.Line, 1,
			"the declaration ran past its until date "+d.Until+" and the file is still an orphan", "decide again: import it, delete it, or renew the declaration with a reason that is still true"))
	default:
		a.stats.IntentionalOrphans++
		a.intentional = append(a.intentional, finding.IntentionalOrphan{Path: f.Path, Since: d.Since, Until: d.Until, Reason: d.Reason, Lift: d.Lift})
	}
}

func (a *analysis) usage(path string) []string {
	var out []string
	for _, e := range a.graph.Importers(path) {
		out = append(out, fmt.Sprintf("used by %s (%s)", source(e), e.How))
	}
	return out
}

func (a *analysis) orphan(file string) {
	fix := a.cfg.Hint(file) + ", or declare it intentional:\n" +
		"# nix-import-lint: intentional-orphan\n" +
		"# reason: <what the file is for and why nothing may import it>\n" +
		"# lift: <the observable that ends this status>\n" +
		"# since: " + a.now.Format("2006-01-02")
	a.findings = append(a.findings, finding.New(finding.OrphanFile, file, 0, 0,
		"nothing imports, references or discovers this file", fix, a.orphanEvidence(file)...))
}

func (a *analysis) orphanEvidence(file string) []string {
	var out []string
	for _, e := range a.graph.Importers(file) {
		if e.From != "" && !a.used[e.From] {
			out = append(out, fmt.Sprintf("imported only by %s (%s), which is itself unused", source(e), e.How))
		}
	}
	for _, d := range a.dynamic[dir(file)] {
		out = append(out, fmt.Sprintf("%s:%d imports a file of %s dynamically (%s): that counts only for a file whose name appears as a string literal somewhere", d.file, d.pos.Line, dir(file), d.text))
	}
	for _, f := range a.inv.Files {
		for _, s := range a.sets[f.Path].Sites {
			if s.Dir != "" && covers(s, dir(file)) {
				out = append(out, fmt.Sprintf("%s:%d enumerates %s at run time (%s); enumerating is not importing: a run-time import belongs under \"discovery\" in the configuration", f.Path, s.Pos.Line, s.Dir, s.Fn))
			}
		}
	}
	return out
}

func covers(s refs.Site, dir string) bool {
	return s.Dir == dir || s.Recursive && strings.HasPrefix(dir+"/", s.Dir+"/")
}

func namesDirectory(set refs.Set, dir string) bool {
	for _, r := range set.Refs {
		if (r.Kind == refs.Dir || r.Kind == refs.File) && r.To == dir {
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

func source(e reach.Edge) string {
	if e.From == "" {
		return "a script"
	}
	if e.Pos.Line == 0 {
		return e.From
	}
	return fmt.Sprintf("%s:%d", e.From, e.Pos.Line)
}

func dir(p string) string { return path.Dir(p) }
