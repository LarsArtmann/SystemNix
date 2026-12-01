// Package finding defines the rules of nix-import-lint and renders their
// findings. Rule IDs are stable: configurations, reports and commit
// messages key on them.
package finding

import (
	"encoding/json"
	"fmt"
	"io"
	"slices"
	"strings"
)

// Version is the tool's version, reported in every output.
const Version = "1.0.0"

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
		if a.Line != b.Line {
			return a.Line - b.Line
		}
		return strings.Compare(a.Rule.ID, b.Rule.ID)
	})
}

// WriteText renders the report for a person: every finding as a block,
// then one verdict line.
func WriteText(w io.Writer, report Report) error {
	var sb strings.Builder
	for _, f := range report.Findings {
		fmt.Fprintf(&sb, "%s  [%s]\n", where(f), f.Rule)
		fmt.Fprintf(&sb, "  %s\n", f.Message)
		for _, e := range f.Evidence {
			fmt.Fprintf(&sb, "  - %s\n", e)
		}
		fmt.Fprintf(&sb, "  fix: %s\n", indent(f.Fix))
	}
	verdict := "OK"
	if !report.OK {
		verdict = "FAIL"
	}
	s := report.Summary
	fmt.Fprintf(&sb, "nix-import-lint %s: %d finding(s) in %d .nix files (%d used, %d intentional orphans, %d orphans)\n",
		verdict, len(report.Findings), s.Files, s.Used, s.IntentionalOrphans, s.Orphans)
	_, err := io.WriteString(w, sb.String())
	return err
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

func where(f Finding) string {
	if f.Line == 0 {
		return f.Path
	}
	return fmt.Sprintf("%s:%d:%d", f.Path, f.Line, f.Col)
}

func indent(s string) string { return strings.ReplaceAll(s, "\n", "\n       ") }
