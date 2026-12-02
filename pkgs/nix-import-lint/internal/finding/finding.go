// Package finding defines the rules of nix-import-lint and renders their
// findings. Rule IDs are stable: configurations, reports and commit
// messages key on them.
package finding

import (
	"cmp"
	"encoding/json"
	"fmt"
	"io"
	"slices"
	"strings"
)

// Version is the tool's version, reported in every output.
const Version = "1.0.0"

// A scope names what a run judged.
const (
	// ScopeTree is the whole tree: every finding fails the run.
	ScopeTree = "tree"
	// ScopeStaged is the commit in the git index: only a finding the
	// commit can have caused fails the run.
	ScopeStaged = "staged"
)

// Rule is one check with its stable identity.
type Rule struct {
	ID   string `json:"id"`
	Name string `json:"name"`
}

func (r Rule) String() string { return r.ID + " " + r.Name }

// The rules. Each name states the defect, never a suspected cause.
var (
	OrphanFile = Rule{"NIL001", "orphan-file"}
	// DeclarationStale: the file declares itself an intentional orphan, but
	// something imports it. The declaration would outlive the next refactor
	// and hide a real orphan later.
	DeclarationStale   = Rule{"NIL002", "declaration-stale"}
	DeclarationInvalid = Rule{"NIL003", "declaration-invalid"}
	DeclarationExpired = Rule{"NIL004", "declaration-expired"}
	DanglingReference  = Rule{"NIL005", "dangling-reference"}
	UntrackedFile      = Rule{"NIL006", "untracked-file"}
	DiscoveryStale     = Rule{"NIL007", "discovery-stale"}
)

// Finding is one defect at one place.
type Finding struct {
	Rule     Rule     `json:"rule"`
	Path     string   `json:"path"`
	Line     int      `json:"line,omitempty"`
	Col      int      `json:"col,omitempty"`
	Message  string   `json:"message"`
	Fix      string   `json:"fix"`
	Evidence []string `json:"evidence,omitempty"`
	// InDiff is set in the staged scope: the commit changes the file, or
	// removes a path, or references an untracked file. Only such a finding
	// fails the run there.
	InDiff bool `json:"inDiff,omitempty"`
}

// Summary counts what the run saw.
type Summary struct {
	Files              int `json:"files"`
	Used               int `json:"used"`
	IntentionalOrphans int `json:"intentionalOrphans"`
	Orphans            int `json:"orphans"`
	ScriptReferences   int `json:"scriptReferences"`
	Discovered         int `json:"discovered"`
}

// Report is the whole result of one run.
type Report struct {
	Tool        string              `json:"tool"`
	Version     string              `json:"version"`
	Scope       string              `json:"scope"`
	OK          bool                `json:"ok"`
	Summary     Summary             `json:"summary"`
	Findings    []Finding           `json:"findings"`
	Intentional []IntentionalOrphan `json:"intentionalOrphans"`
}

// IntentionalOrphan is one documented orphan, for the register output.
type IntentionalOrphan struct {
	Path   string `json:"path"`
	Since  string `json:"since"`
	Until  string `json:"until,omitempty"`
	Reason string `json:"reason"`
	Lift   string `json:"lift"`
}

// New builds a Finding.
func New(rule Rule, path string, line, col int, message, fix string, evidence ...string) Finding {
	return Finding{Rule: rule, Path: path, Line: line, Col: col, Message: message, Fix: fix, Evidence: evidence}
}

// Sort orders findings by path, line and rule so two runs compare.
func Sort(findings []Finding) {
	slices.SortFunc(findings, func(a, b Finding) int {
		if c := strings.Compare(a.Path, b.Path); c != 0 {
			return c
		}
		if c := cmp.Compare(a.Line, b.Line); c != 0 {
			return c
		}
		return strings.Compare(a.Rule.ID, b.Rule.ID)
	})
}

// WriteText renders the report for a person: every finding that fails the
// run as a block, the others as one line each, then one verdict line.
func WriteText(w io.Writer, report Report) error {
	out := &writer{w: w}
	var rest []Finding
	for _, f := range report.Findings {
		if report.Scope == ScopeStaged && !f.InDiff {
			rest = append(rest, f)
			continue
		}
		writeFinding(out, f)
	}
	if len(rest) > 0 {
		out.write(fmt.Sprintf("already in the tree, not caused by this commit (%d):\n", len(rest)))
		for _, f := range rest {
			out.write(fmt.Sprintf("  %s  [%s] %s\n", where(f), f.Rule, f.Message))
		}
	}
	writeVerdict(out, report, len(rest))
	return out.err
}

// WriteJSON renders the report for a machine.
func WriteJSON(w io.Writer, report Report) error {
	if report.Findings == nil {
		report.Findings = []Finding{}
	}
	if report.Intentional == nil {
		report.Intentional = []IntentionalOrphan{}
	}
	enc := json.NewEncoder(w)
	enc.SetIndent("", "  ")
	return enc.Encode(report)
}

func writeFinding(out *writer, f Finding) {
	out.write(fmt.Sprintf("%s  [%s]\n", where(f), f.Rule))
	out.write("  " + f.Message + "\n")
	for _, e := range f.Evidence {
		out.write("  - " + e + "\n")
	}
	out.write("  fix: " + strings.ReplaceAll(f.Fix, "\n", "\n       ") + "\n")
}

func writeVerdict(out *writer, report Report, rest int) {
	verdict := "OK"
	if !report.OK {
		verdict = "FAIL"
	}
	if report.Scope == ScopeStaged {
		out.write(fmt.Sprintf("nix-import-lint %s (staged): %d finding(s) this commit must fix, %d already in the tree\n",
			verdict, len(report.Findings)-rest, rest))
		return
	}
	s := report.Summary
	out.write(fmt.Sprintf("nix-import-lint %s: %d finding(s) in %d .nix files (%d used, %d intentional orphans, %d orphans)\n",
		verdict, len(report.Findings), s.Files, s.Used, s.IntentionalOrphans, s.Orphans))
}

func where(f Finding) string {
	if f.Line == 0 {
		return f.Path
	}
	return fmt.Sprintf("%s:%d:%d", f.Path, f.Line, f.Col)
}

// writer remembers the first failed write: a report that never reached
// the reader must not look like a pass.
type writer struct {
	w   io.Writer
	err error
}

// write writes text and remembers the first failed write: a report that
// never reached the reader must not look like a pass.
func (out *writer) write(text string) {
	if out.err == nil {
		_, out.err = io.WriteString(out.w, text)
	}
}
