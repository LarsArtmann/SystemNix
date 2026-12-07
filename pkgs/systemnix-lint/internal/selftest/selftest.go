// Package selftest proves the exit contract of systemnix-lint on rules
// written for the proof: a FAIL finding exits 1, warnings alone exit 0,
// a rule that cannot run exits 2. The command runs the same cases with
// -selftest, and the test suite asserts each case.
package selftest

import (
	"errors"
	"fmt"
	"io"
	"strings"

	"github.com/larsartmann/systemnix/systemnix-lint/internal/finding"
	"github.com/larsartmann/systemnix/systemnix-lint/internal/rule"
)

// Case is one probe of the exit contract: its rules, what the commit
// stages, and the exit code the run must produce.
type Case struct {
	Name string
	// Staged selects the staged scope; StagedPaths is what the commit
	// touches there.
	Staged      bool
	StagedPaths []string
	Rules       []rule.Rule
	Want        int
}

// probeRule identifies every finding of a probe. No real rule uses its
// ID.
var probeRule = finding.Rule{ID: "SELFTEST", Name: "probe"}

// Cases are the probes of the exit contract. Each states one line of
// it; a case that disappears takes its proof with it, which the test
// suite refuses.
var Cases = []Case{
	probe("no rule registered", finding.ExitClean),
	probe("a rule that finds nothing", finding.ExitClean, emitting("empty")),
	probe("a FAIL finding", finding.ExitFindings, emitting("fail", failing("a.nix"))),
	probe("only WARN findings", finding.ExitClean,
		emitting("warn", warning("a.nix"), warning("b.nix"))),
	probe("a FAIL finding next to WARN findings", finding.ExitFindings,
		emitting("both", failing("a.nix"), warning("b.nix"))),
	probe("a rule that cannot run", finding.ExitError, broken("broken")),
	probe("a rule that cannot run after another rule found", finding.ExitError,
		emitting("fail", failing("a.nix")), broken("broken")),
	staged("the commit changes the failing file", finding.ExitFindings, []string{"a.nix"},
		emitting("fail", failing("a.nix"))),
	staged("the failing file is already in the tree", finding.ExitClean, []string{"b.nix"},
		emitting("fail", failing("a.nix"))),
	staged("a WARN finding never fails", finding.ExitClean, nil,
		emitting("warn", warning("a.nix"))),
	staged("a rule marks a finding the commit causes", finding.ExitFindings, nil,
		emitting("caused", caused("a.nix"))),
}

// Check runs every case the way the command does and prints one line
// per case. The exit code is ExitClean when every case behaves as its
// contract says, ExitFindings otherwise.
func Check(w io.Writer, cases []Case) int {
	var out strings.Builder
	failed := 0
	for _, c := range cases {
		code := exit(c)
		state := "ok  "
		if code != c.Want {
			state = "FAIL"
			failed++
		}
		fmt.Fprintf(&out, "%s %s: exit %d, want %d\n", state, c.Name, code, c.Want)
	}
	fmt.Fprintf(&out, "%s selftest: %d case(s), %d failed\n", finding.ToolName, len(cases), failed)
	if _, err := io.WriteString(w, out.String()); err != nil {
		return finding.ExitError
	}
	if failed > 0 {
		return finding.ExitFindings
	}
	return finding.ExitClean
}

// Run proves the exit contract on the cases. The command's -selftest
// exits with what Run returns.
func Run(w io.Writer) int { return Check(w, Cases) }

// exit is one case run through the same two calls the command makes.
func exit(c Case) int {
	return finding.ExitCode(rule.Run(context(c), c.Rules))
}

// context is what the rules of a case see. The probes read nothing, so
// there is no root.
func context(c Case) rule.Context {
	return rule.Context{Staged: c.Staged, StagedPaths: c.StagedPaths}
}

// probe is a case of the tree scope.
func probe(name string, want int, rules ...rule.Rule) Case {
	return Case{Name: name, Rules: rules, Want: want}
}

// staged is a case of the staged scope.
func staged(name string, want int, paths []string, rules ...rule.Rule) Case {
	return Case{Name: name, Staged: true, StagedPaths: paths, Rules: rules, Want: want}
}

// emitting is a rule that reports its findings and nothing else.
func emitting(name string, findings ...finding.Finding) rule.Rule {
	return stub{name: name, findings: findings}
}

// broken is a rule that cannot run.
func broken(name string) rule.Rule {
	return stub{name: name, err: errors.New("cannot read the file")}
}

// failing is a finding that must block.
func failing(path string) finding.Finding {
	return finding.New(finding.Fail, probeRule, path, 1, 1, "a defect that must block", "fix it")
}

// warning is a finding that is reported and never blocks.
func warning(path string) finding.Finding {
	return finding.New(finding.Warn, probeRule, path, 2, 1, "a defect that may wait", "fix it when convenient")
}

// caused is a FAIL finding that its rule marks as caused by the commit,
// where no staged path says so.
func caused(path string) finding.Finding {
	f := failing(path)
	f.InDiff = true
	return f
}

// stub is a rule that returns what it was built with and reads nothing.
type stub struct {
	name     string
	findings []finding.Finding
	err      error
}

var _ rule.Rule = stub{}

func (s stub) Name() string     { return s.name }
func (s stub) Describe() string { return "a rule written for the selftest" }
func (s stub) Run(rule.Context) ([]finding.Finding, error) {
	return s.findings, s.err
}
