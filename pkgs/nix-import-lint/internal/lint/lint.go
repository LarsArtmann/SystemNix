// Package lint runs the analysis: it reads every .nix file of the
// repository, wires the reference graph, and judges each file against it.
//
// A file is used when an entrypoint reaches it: through a path or root
// string, through the default.nix of an imported directory, through a
// dynamic import whose filename appears as a string literal, through a
// declared discovery rule, or because a script names it. Every file that
// is not used must carry a complete intentional-orphan declaration.
//
// Two scopes exist. The tree scope fails on any finding. The staged
// scope judges the commit in the git index and fails only on a finding
// the commit can have caused, so that work in progress elsewhere in a
// shared tree never blocks an unrelated commit.
package lint

import (
	"fmt"
	"path"
	"slices"
	"time"

	"github.com/larsartmann/systemnix/nix-import-lint/internal/config"
	"github.com/larsartmann/systemnix/nix-import-lint/internal/declaration"
	"github.com/larsartmann/systemnix/nix-import-lint/internal/finding"
	"github.com/larsartmann/systemnix/nix-import-lint/internal/inventory"
	"github.com/larsartmann/systemnix/nix-import-lint/internal/nixlex"
	"github.com/larsartmann/systemnix/nix-import-lint/internal/reach"
	"github.com/larsartmann/systemnix/nix-import-lint/internal/refs"
)

// Options configures one run.
type Options struct {
	Root string
	// Config is the loaded configuration; Run validates it again.
	Config config.Config
	// ConfigName is how the configuration file is named in findings
	// about it.
	ConfigName string
	Now        time.Time
	// Staged selects the staged scope (see the package comment).
	Staged bool
}

// Result is the report plus what explains it. Only Run builds one.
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
	// scriptMentions is keyed by the .nix file and lists the scripts
	// that name it.
	scriptMentions map[string][]string
	findings       []finding.Finding
	intentional    []finding.IntentionalOrphan
	stats          finding.Summary
	scope          string
}

// Run analyses the repository and never reports a verdict on an input it
// could not read: an unreadable or unlexable file, a missing entrypoint,
// an invalid configuration or an empty file set is an error.
func Run(opts Options) (*Result, error) {
	inv, err := load(opts)
	if err != nil {
		return nil, err
	}
	a := newAnalysis(opts, inv)
	if err := a.extract(); err != nil {
		return nil, err
	}
	if err := a.wire(); err != nil {
		return nil, err
	}
	a.judge()
	if opts.Staged {
		if err := a.markStaged(); err != nil {
			return nil, err
		}
	}
	finding.Sort(a.findings)
	return &Result{Report: a.report(), a: a}, nil
}

// load validates the options and lists the repository. It is the gate that
// keeps a run from passing on input it does not understand.
func load(opts Options) (*inventory.Inventory, error) {
	if err := opts.Config.Validate(); err != nil {
		return nil, fmt.Errorf("invalid configuration: %w", err)
	}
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
	return inv, nil
}

func newAnalysis(opts Options, inv *inventory.Inventory) *analysis {
	return &analysis{
		cfg: opts.Config, cfgName: opts.ConfigName, now: opts.Now, inv: inv,
		sets: map[string]refs.Set{}, decls: map[string][]declaration.Declaration{},
		graph: reach.New(), names: map[string]bool{}, dynamic: map[string][]dynamicRef{},
		scriptMentions: map[string][]string{}, scope: finding.ScopeTree,
	}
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
	return finding.Report{
		Tool: "nix-import-lint", Version: finding.Version, Scope: a.scope, OK: a.clean(),
		Summary: a.stats, Findings: a.findings, Intentional: a.intentional,
	}
}

// clean says whether the run passes in its scope.
func (a *analysis) clean() bool {
	for _, f := range a.findings {
		if a.scope == finding.ScopeTree || f.InDiff {
			return false
		}
	}
	return true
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
