package finding

import (
	"encoding/json"
	"errors"
	"reflect"
	"strings"
	"testing"
)

var orphan = New(OrphanFile, "b.nix", 0, 0, "nothing imports this file", "import it, or declare it intentional:\n# reason: x")
var dangling = New(DanglingReference, "a.nix", 7, 19, "references gone.nix, which does not exist", "restore the file", "as written: ./gone.nix")

func TestSortOrdersByPathLineAndRule(t *testing.T) {
	t.Parallel()
	got := []Finding{
		New(DeclarationStale, "a.nix", 7, 1, "", ""),
		orphan,
		New(UntrackedFile, "b.nix", 0, 0, "", ""),
		dangling,
	}
	Sort(got)
	want := []string{"a.nix:7:NIL002", "a.nix:7:NIL005", "b.nix:0:NIL001", "b.nix:0:NIL006"}
	for i, f := range got {
		if got := f.Path + ":" + itoa(f.Line) + ":" + f.Rule.ID; got != want[i] {
			t.Fatalf("position %d: got %s, want %s", i, got, want[i])
		}
	}
}

func TestWriteTextTree(t *testing.T) {
	t.Parallel()
	report := Report{
		Tool: "nix-import-lint", Version: Version, Scope: ScopeTree, OK: false,
		Summary:  Summary{Files: 2, Used: 1, Orphans: 1},
		Findings: []Finding{dangling, orphan},
	}
	var sb strings.Builder
	if err := WriteText(&sb, report); err != nil {
		t.Fatal(err)
	}
	want := `a.nix:7:19  [NIL005 dangling-reference]
  references gone.nix, which does not exist
  - as written: ./gone.nix
  fix: restore the file
b.nix  [NIL001 orphan-file]
  nothing imports this file
  fix: import it, or declare it intentional:
       # reason: x
nix-import-lint FAIL: 2 finding(s) in 2 .nix files (1 used, 0 intentional orphans, 1 orphans)
`
	if sb.String() != want {
		t.Fatalf("text report:\n got %q\nwant %q", sb.String(), want)
	}
}

func TestWriteTextClean(t *testing.T) {
	t.Parallel()
	report := Report{Tool: "nix-import-lint", Version: Version, Scope: ScopeTree, OK: true, Summary: Summary{Files: 1, Used: 1}}
	var sb strings.Builder
	if err := WriteText(&sb, report); err != nil {
		t.Fatal(err)
	}
	want := "nix-import-lint OK: 0 finding(s) in 1 .nix files (1 used, 0 intentional orphans, 0 orphans)\n"
	if sb.String() != want {
		t.Fatalf("clean report: got %q, want %q", sb.String(), want)
	}
}

// renderText writes the report and returns the text, failing on an error.
func renderText(t *testing.T, report Report) string {
	t.Helper()
	var sb strings.Builder
	if err := WriteText(&sb, report); err != nil {
		t.Fatal(err)
	}
	return sb.String()
}

// checkReportText fails when the rendered report is not the wanted text.
func checkReportText(t *testing.T, report Report, want, label string) {
	t.Helper()
	if got := renderText(t, report); got != want {
		t.Fatalf(label+":\n got %q\nwant %q", got, want)
	}
}

func TestWriteTextStaged(t *testing.T) {
	t.Parallel()
	mine := dangling
	mine.InDiff = true
	report := Report{
		Tool: "nix-import-lint", Version: Version, Scope: ScopeStaged, OK: false,
		Summary:  Summary{Files: 2, Used: 1, Orphans: 1},
		Findings: []Finding{mine, orphan},
	}
	want := `a.nix:7:19  [NIL005 dangling-reference]
  references gone.nix, which does not exist
  - as written: ./gone.nix
  fix: restore the file
already in the tree, not caused by this commit (1):
  b.nix  [NIL001 orphan-file] nothing imports this file
nix-import-lint FAIL (staged): 1 finding(s) this commit must fix, 1 already in the tree
`
	checkReportText(t, report, want, "staged report")
	report.OK = true
	report.Findings = []Finding{orphan}
	want = `already in the tree, not caused by this commit (1):
  b.nix  [NIL001 orphan-file] nothing imports this file
nix-import-lint OK (staged): 0 finding(s) this commit must fix, 1 already in the tree
`
	checkReportText(t, report, want, "staged report with nothing owed")
}

func TestWriteJSON(t *testing.T) {
	t.Parallel()
	report := Report{
		Tool: "nix-import-lint", Version: Version, Scope: ScopeTree, OK: false,
		Summary:     Summary{Files: 2, Used: 1, Orphans: 1},
		Findings:    []Finding{{Rule: UntrackedFile, Path: "u.nix", Message: "untracked", Fix: "git add", InDiff: true}},
		Intentional: []IntentionalOrphan{},
	}
	var sb strings.Builder
	if err := WriteJSON(&sb, report); err != nil {
		t.Fatal(err)
	}
	var back Report
	if err := json.Unmarshal([]byte(sb.String()), &back); err != nil {
		t.Fatalf("the JSON report does not parse: %v\n%s", err, sb.String())
	}
	if !reflect.DeepEqual(back, report) {
		t.Fatalf("round trip:\n got %+v\nwant %+v", back, report)
	}
	if !strings.Contains(sb.String(), `"inDiff": true`) || !strings.Contains(sb.String(), `"id": "NIL006"`) {
		t.Fatalf("field names: %s", sb.String())
	}
	sb.Reset()
	if err := WriteJSON(&sb, Report{}); err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(sb.String(), `"findings": []`) || !strings.Contains(sb.String(), `"intentionalOrphans": []`) {
		t.Fatalf("empty lists, not null: %s", sb.String())
	}
}

type failing struct{ err error }

func (f failing) Write([]byte) (int, error) { return 0, f.err }

func TestWriteReportsAFailedWrite(t *testing.T) {
	t.Parallel()
	want := errors.New("disk full")
	w := failing{err: want}
	report := Report{Findings: []Finding{orphan}, Intentional: []IntentionalOrphan{{Path: "b.nix"}}}
	if err := WriteText(w, report); !errors.Is(err, want) {
		t.Fatalf("WriteText: got %v", err)
	}
	if err := WriteJSON(w, report); !errors.Is(err, want) {
		t.Fatalf("WriteJSON: got %v", err)
	}
	if err := WriteText(w, Report{}); !errors.Is(err, want) {
		t.Fatalf("WriteText of an empty report must still write its verdict: got %v", err)
	}
}

func itoa(n int) string {
	if n == 0 {
		return "0"
	}
	var digits []byte
	for n > 0 {
		digits = append([]byte{byte('0' + n%10)}, digits...)
		n /= 10
	}
	return string(digits)
}
