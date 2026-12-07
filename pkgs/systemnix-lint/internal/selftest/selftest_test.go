package selftest

import (
	"errors"
	"strings"
	"testing"

	"github.com/larsartmann/systemnix/systemnix-lint/internal/finding"
	"github.com/larsartmann/systemnix/systemnix-lint/internal/rule"
)

// TestExitContract runs every case the way the command does.
func TestExitContract(t *testing.T) {
	t.Parallel()
	for _, c := range Cases {
		t.Run(c.Name, func(t *testing.T) {
			t.Parallel()
			if code := exit(c); code != c.Want {
				t.Fatalf("exit code %d, want %d", code, c.Want)
			}
		})
	}
}

// TestARuleThatCannotRunIsNamed: the error behind a 2 names the rule.
func TestARuleThatCannotRunIsNamed(t *testing.T) {
	t.Parallel()
	_, err := rule.Run(rule.Context{}, []rule.Rule{broken("broken")})
	if err == nil || !strings.Contains(err.Error(), "rule broken: cannot read the file") {
		t.Fatalf("the error must name the rule and the cause: %v", err)
	}
}

// TestRunPassesItsOwnCases: the harness is green on the contract.
func TestRunPassesItsOwnCases(t *testing.T) {
	t.Parallel()
	var out strings.Builder
	if code := Run(&out); code != finding.ExitClean {
		t.Fatalf("exit code %d, want %d\n%s", code, finding.ExitClean, out.String())
	}
	text := out.String()
	if lines := strings.Count(text, "\n"); lines != len(Cases)+1 {
		t.Fatalf("%d lines for %d cases:\n%s", lines, len(Cases), text)
	}
	if strings.HasPrefix(text, "FAIL ") || strings.Contains(text, "\nFAIL ") || !strings.HasSuffix(text, " 0 failed\n") {
		t.Fatalf("a passing harness prints no failing case:\n%s", text)
	}
}

// TestCheckFailsAWrongContract: a harness that cannot fail proves
// nothing.
func TestCheckFailsAWrongContract(t *testing.T) {
	t.Parallel()
	wrong := probe("a FAIL finding said to pass", finding.ExitClean, emitting("fail", failing("a.nix")))
	var out strings.Builder
	if code := Check(&out, []Case{wrong}); code != finding.ExitFindings {
		t.Fatalf("exit code %d, want %d\n%s", code, finding.ExitFindings, out.String())
	}
	if !strings.Contains(out.String(), "FAIL a FAIL finding said to pass: exit 1, want 0\n") {
		t.Fatalf("the failing line names the case and both codes:\n%s", out.String())
	}
}

// TestCasesCoverEveryExitCode: a deleted probe must fail the suite.
func TestCasesCoverEveryExitCode(t *testing.T) {
	t.Parallel()
	var seen [3]int
	for _, c := range Cases {
		if c.Want < finding.ExitClean || c.Want > finding.ExitError {
			t.Fatalf("case %q wants exit %d, which no run produces", c.Name, c.Want)
		}
		seen[c.Want]++
	}
	for code, n := range seen {
		if n == 0 {
			t.Fatalf("no case wants exit %d", code)
		}
	}
}

// TestCasesAreWellFormed: two cases under one name hide behind each
// other in the output.
func TestCasesAreWellFormed(t *testing.T) {
	t.Parallel()
	seen := map[string]bool{}
	for _, c := range Cases {
		if c.Name == "" || seen[c.Name] {
			t.Fatalf("case name %q is empty or used twice", c.Name)
		}
		seen[c.Name] = true
	}
}

type closedPipe struct{ err error }

func (w closedPipe) Write([]byte) (int, error) { return 0, w.err }

// TestCheckReportsAFailedWrite: lines nobody read are no proof.
func TestCheckReportsAFailedWrite(t *testing.T) {
	t.Parallel()
	if code := Check(closedPipe{errors.New("closed pipe")}, Cases); code != finding.ExitError {
		t.Fatalf("exit code %d, want %d", code, finding.ExitError)
	}
}
