// Package finding defines what systemnix-lint reports and how a report
// decides the exit code. Rule IDs are stable: configurations, reports and
// commit messages key on them.
package finding

import (
	"cmp"
	"encoding/json"
	"fmt"
	"io"
	"slices"
	"strings"
)

// Version is the tool's version, reported in every output. It is the
// version of the Nix package: bump pkgs/systemnix-lint.nix with it.
const Version = "0.1.0"

// ToolName is how the tool names itself in every report and message.
const ToolName = "systemnix-lint"

// The exit codes. A 2 fails every hook and check that runs the tool: a
// run without a verdict is never a pass.
const (
	// ExitClean is the code of a run that no finding fails.
	ExitClean = 0
	// ExitFindings is the code of a run that at least one FAIL finding
	// fails.
	ExitFindings = 1
	// ExitError is the code of a run that could not produce a verdict.
	ExitError = 2
)

// A scope names what a run judged.
const (
	// ScopeTree is the whole tree: every FAIL finding fails the run.
	ScopeTree = "tree"
	// ScopeStaged is the commit in the git index: only a finding the
	// commit can have caused fails the run.
	ScopeStaged = "staged"
)

// Severity says what a finding does to the exit code.
type Severity string

const (
	// Fail fails the run.
	Fail Severity = "FAIL"
	// Warn is reported and never fails the run.
	Warn Severity = "WARN"
)

// Confidence says how sure a rule is that what it reports is real.
type Confidence string

const (
	High   Confidence = "high"
	Medium Confidence = "medium"
	Low    Confidence = "low"
)

// Rule is one check with its stable identity.
type Rule struct {
	ID   string `json:"id"`
	Name string `json:"name"`
}

func (r Rule) String() string { return r.ID + " " + r.Name }

// Finding is one defect at one place.
type Finding struct {
	Rule Rule `json:"rule"`
	// Path is relative to the root and uses forward slashes; it is empty
	// for a finding about the commit as a whole.
	Path string `json:"path"`
	Line int    `json:"line,omitempty"`
	Col  int    `json:"col,omitempty"`
	// Message states the defect, never a suspected cause.
	Message   string     `json:"message"`
	Fix       string     `json:"fix"`
	Evidence  []string   `json:"evidence,omitempty"`
	Severity  Severity   `json:"severity"`
	Confidence Confidence `json:"confidence"`
	// InDiff is set in the staged scope: the commit changes the file, or
	// causes the finding another way. Only such a finding fails the run
	// there.
	InDiff bool `json:"inDiff,omitempty"`
}

// New builds a Finding of the given severity, with High confidence. A
// finding about a whole file or the commit takes 0 for line and col.
func New(severity Severity, rule Rule, path string, line, col int, message, fix string, evidence ...string) Finding {
	return Finding{
		Rule: rule, Path: path, Line: line, Col: col, Message: message, Fix: fix,
		Evidence: evidence, Severity: severity, Confidence: High,
	}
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

// Report is the whole result of one run.
type Report struct {
	Tool    string    `json:"tool"`
	Version string    `json:"version"`
	Scope   string    `json:"scope"`
	// Rules is how many rules ran. A report of zero rules prints no
	// verdict: nothing was judged.
	Rules    int       `json:"rules"`
	Findings []Finding `json:"findings"`
}

// NewReport builds the report of a run. It sorts findings in place.
func NewReport(scope string, rules int, findings []Finding) Report {
	Sort(findings)
	return Report{
		Tool: ToolName, Version: Version, Scope: scope,
		Rules: rules, Findings: findings,
	}
}

// Fails says whether f fails the run in the report's scope. A finding of
// a severity the report does not know fails too: a defect that cannot be
// graded is never a pass.
func (r Report) Fails(f Finding) bool {
	if f.Severity == Warn {
		return false
	}
	return r.Scope != ScopeStaged || f.InDiff
}

// OK says whether the run passes: no finding fails it.
func (r Report) OK() bool { return ExitCode(r, nil) == ExitClean }

// ExitCode is the exit status of a run that produced report and err:
// ExitError when the run could not produce a verdict, ExitFindings when
// a finding fails the run, ExitClean otherwise. It reads the findings
// and never a stored verdict, so a report built by hand cannot pass with
// a failing finding in it.
func ExitCode(report Report, err error) int {
	if err != nil {
		return ExitError
	}
	for _, f := range report.Findings {
		if report.Fails(f) {
			return ExitFindings
		}
	}
	return ExitClean
}

// Render writes the report for a person: every finding that fails the
// run as a block, the others as one line each, then one verdict line.
func (r Report) Render(w io.Writer) error {
	out := &writer{w: w}
	if r.Rules == 0 && len(r.Findings) == 0 {
		out.write(ToolName + ": 0 rules, 0 findings\n")
		return out.err
	}
	var rest, warnings []Finding
	for _, f := range r.Findings {
		switch {
		case r.Fails(f):
			writeFinding(out, f)
		case f.Severity == Warn:
			warnings = append(warnings, f)
		default:
			rest = append(rest, f)
		}
	}
	writeSection(out, "already in the tree, not caused by this commit", rest)
	writeSection(out, "warnings that do not fail the run", warnings)
	writeVerdict(out, r, len(rest), len(warnings))
	return out.err
}

// WriteJSON renders the report for a machine. The verdict is the field
// ok, and an empty list stays a list.
func WriteJSON(w io.Writer, report Report) error {
	if report.Findings == nil {
		report.Findings = []Finding{}
	}
	enc := json.NewEncoder(w)
	enc.SetIndent("", "  ")
	return enc.Encode(jsonReport{Report: report, OK: report.OK()})
}

// jsonReport is the document of WriteJSON: the report and its verdict.
type jsonReport struct {
	Report
	OK bool `json:"ok"`
}

func writeFinding(out *writer, f Finding) {
	out.write(fmt.Sprintf("%s  [%s]\n", where(f), f.Rule))
	out.write("  " + f.Message + "\n")
	for _, e := range f.Evidence {
		out.write("  - " + e + "\n")
	}
	out.write("  fix: " + strings.ReplaceAll(f.Fix, "\n", "\n       ") + "\n")
}

// writeSection writes a title and one line per finding, unless there
// are none.
func writeSection(out *writer, title string, findings []Finding) {
	if len(findings) == 0 {
		return
	}
	out.write(fmt.Sprintf("%s (%d):\n", title, len(findings)))
	for _, f := range findings {
		out.write(fmt.Sprintf("  %s  [%s] %s\n", where(f), f.Rule, f.Message))
	}
}

func writeVerdict(out *writer, r Report, rest, warnings int) {
	verdict := "OK"
	if !r.OK() {
		verdict = "FAIL"
	}
	failing := len(r.Findings) - rest - warnings
	if r.Scope == ScopeStaged {
		out.write(fmt.Sprintf("%s %s (staged): %d rule(s), %d finding(s) this commit must fix, %d already in the tree, %d warning(s)\n",
			ToolName, verdict, r.Rules, failing, rest, warnings))
		return
	}
	out.write(fmt.Sprintf("%s %s: %d rule(s), %d finding(s) fail the run, %d warning(s)\n",
		ToolName, verdict, r.Rules, failing, warnings))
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
