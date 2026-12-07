package finding

import (
	"encoding/json"
	"errors"
	"fmt"
	"reflect"
	"strings"
	"testing"
)

var probe = Rule{ID: "SNL001", Name: "probe"}

var blocks = New(Fail, probe, "b.nix", 0, 0,
	"nothing imports this file", "import it, or declare it intentional:\n# reason: x")
var warns = New(Warn, probe, "a.nix", 7, 19,
	"references gone.nix, which does not exist", "restore the file", "as written: ./gone.nix")

func TestSortOrdersByPathLineAndRule(t *testing.T) {
	t.Parallel()
	got := []Finding{
		New(Fail, Rule{ID: "SNL002"}, "a.nix", 7, 1, "", ""),
		blocks,
		New(Warn, Rule{ID: "SNL003"}, "b.nix", 0, 0, "", ""),
		New(Fail, Rule{ID: "SNL001"}, "a.nix", 7, 1, "", ""),
	}
	Sort(got)
	want := []string{"a.nix:7:SNL001", "a.nix:7:SNL002", "b.nix:0:SNL001", "b.nix:0:SNL003"}
	for i, f := range got {
		if got := fmt.Sprintf("%s:%d:%s", f.Path, f.Line, f.Rule.ID); got != want[i] {
			t.Fatalf("position %d: got %s, want %s", i, got, want[i])
		}
	}
}

// render writes the report and returns the text, failing on an error.
func render(t *testing.T, report Report) string {
	t.Helper()
	var sb strings.Builder
	if err := report.Render(&sb); err != nil {
		t.Fatal(err)
	}
	return sb.String()
}

// checkText fails when the rendered report is not the wanted text.
func checkText(t *testing.T, report Report, want, label string) {
	t.Helper()
	if got := render(t, report); got != want {
		t.Fatalf(label+":\n got %q\nwant %q", got, want)
	}
}

func TestRenderTree(t *testing.T) {
	t.Parallel()
	report := NewReport(ScopeTree, 2, []Finding{warns, blocks})
	want := `b.nix  [SNL001 probe]
  nothing imports this file
  fix: import it, or declare it intentional:
       # reason: x
warnings that do not fail the run (1):
  a.nix:7:19  [SNL001 probe] references gone.nix, which does not exist
systemnix-lint FAIL: 2 rule(s), 1 finding(s) fail the run, 1 warning(s)
`
	checkText(t, report, want, "text report")
}

func TestRenderClean(t *testing.T) {
	t.Parallel()
	want := "systemnix-lint OK: 3 rule(s), 0 finding(s) fail the run, 0 warning(s)\n"
	checkText(t, NewReport(ScopeTree, 3, nil), want, "clean report")
}

func TestRenderZeroRules(t *testing.T) {
	t.Parallel()
	want := "systemnix-lint: 0 rules, 0 findings\n"
	checkText(t, NewReport(ScopeTree, 0, nil), want, "a report without rules")
}

func TestRenderStaged(t *testing.T) {
	t.Parallel()
	mine := warns
	mine.Severity, mine.InDiff = Fail, true
	late := New(Warn, probe, "c.nix", 2, 1, "a defect that may wait", "later")
	report := NewReport(ScopeStaged, 3, []Finding{mine, blocks, late})
	want := `a.nix:7:19  [SNL001 probe]
  references gone.nix, which does not exist
  - as written: ./gone.nix
  fix: restore the file
already in the tree, not caused by this commit (1):
  b.nix  [SNL001 probe] nothing imports this file
warnings that do not fail the run (1):
  c.nix:2:1  [SNL001 probe] a defect that may wait
systemnix-lint FAIL (staged): 3 rule(s), 1 finding(s) this commit must fix, 1 already in the tree, 1 warning(s)
`
	checkText(t, report, want, "staged report")
}

func TestRenderStagedWithNothingOwed(t *testing.T) {
	t.Parallel()
	report := NewReport(ScopeStaged, 1, []Finding{blocks})
	want := `already in the tree, not caused by this commit (1):
  b.nix  [SNL001 probe] nothing imports this file
systemnix-lint OK (staged): 1 rule(s), 0 finding(s) this commit must fix, 1 already in the tree, 0 warning(s)
`
	checkText(t, report, want, "staged report with nothing owed")
}

// staged is a staged report of one finding.
func staged(f Finding, inDiff bool) Report {
	f.InDiff = inDiff
	return NewReport(ScopeStaged, 1, []Finding{f})
}

var exitCodeCases = []struct {
	name   string
	report Report
	err    error
	want   int
}{
	{"no finding", NewReport(ScopeTree, 1, nil), nil, ExitClean},
	{"a FAIL finding", NewReport(ScopeTree, 1, []Finding{blocks}), nil, ExitFindings},
	{"only WARN findings", NewReport(ScopeTree, 1, []Finding{warns}), nil, ExitClean},
	{"a FAIL finding next to WARN findings", NewReport(ScopeTree, 1, []Finding{warns, blocks}), nil, ExitFindings},
	{"staged: the commit changes the failing file", staged(blocks, true), nil, ExitFindings},
	{"staged: the failing file is already in the tree", staged(blocks, false), nil, ExitClean},
	{"an unknown severity fails closed", NewReport(ScopeTree, 1, []Finding{{Rule: probe, Path: "a.nix"}}), nil, ExitFindings},
	{"a report built by hand", Report{Rules: 1, Findings: []Finding{{Rule: probe, Severity: Fail}}}, nil, ExitFindings},
	{"a run without a verdict", Report{}, errors.New("no verdict"), ExitError},
	{"a run without a verdict and a FAIL finding", NewReport(ScopeTree, 1, []Finding{blocks}), errors.New("no verdict"), ExitError},
}

func TestExitCode(t *testing.T) {
	t.Parallel()
	for _, tc := range exitCodeCases {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			if got := ExitCode(tc.report, tc.err); got != tc.want {
				t.Fatalf("exit code %d, want %d", got, tc.want)
			}
		})
	}
}

func TestWriteJSON(t *testing.T) {
	t.Parallel()
	report := NewReport(ScopeTree, 2, []Finding{blocks, warns})
	var sb strings.Builder
	if err := WriteJSON(&sb, report); err != nil {
		t.Fatal(err)
	}
	var back struct {
		Report
		OK bool `json:"ok"`
	}
	if err := json.Unmarshal([]byte(sb.String()), &back); err != nil {
		t.Fatalf("the JSON report does not parse: %v\n%s", err, sb.String())
	}
	if !reflect.DeepEqual(back.Report, report) || back.OK {
		t.Fatalf("round trip:\n got %+v, ok %v\nwant %+v, ok false", back.Report, back.OK, report)
	}
	for _, field := range []string{`"severity": "FAIL"`, `"severity": "WARN"`, `"confidence": "high"`, `"rules": 2`} {
		if !strings.Contains(sb.String(), field) {
			t.Fatalf("field names: the report lacks %s:\n%s", field, sb.String())
		}
	}
}

func TestWriteJSONOfAnEmptyReport(t *testing.T) {
	t.Parallel()
	var sb strings.Builder
	if err := WriteJSON(&sb, Report{}); err != nil {
		t.Fatal(err)
	}
	if text := sb.String(); !strings.Contains(text, `"findings": []`) || !strings.Contains(text, `"ok": true`) {
		t.Fatalf("an empty list stays a list, and nobody judges an empty report: %s", text)
	}
}

type failing struct{ err error }

func (f failing) Write([]byte) (int, error) { return 0, f.err }

// TestRenderReportsAFailedWrite: a report that never reached the reader
// must not look like a pass.
func TestRenderReportsAFailedWrite(t *testing.T) {
	t.Parallel()
	want := errors.New("disk full")
	if err := NewReport(ScopeTree, 1, []Finding{blocks}).Render(failing{err: want}); !errors.Is(err, want) {
		t.Fatalf("Render: got %v", err)
	}
	if err := NewReport(ScopeTree, 0, nil).Render(failing{err: want}); !errors.Is(err, want) {
		t.Fatalf("a report without rules must still write its line: got %v", err)
	}
}
