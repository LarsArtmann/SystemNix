package doclinks

import (
	"errors"
	"io/fs"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"slices"
	"strings"
	"testing"

	"github.com/larsartmann/systemnix/systemnix-lint/internal/finding"
	"github.com/larsartmann/systemnix/systemnix-lint/internal/rule"
)

// The scratch trees stand in the todo library, docs/todo, which the
// gate's LIVING_DOCS globs: a document written there is a living doc
// and the rule reads it without a list of its own.

// targetDoc is the shell selftest's target.md: the headings a link can
// point at, two that share a slug, and one inside a fence that none can.
const targetDoc = "# Title\n\n## Section One\ntext\n\n## Dotted. Heading (v2)!\nmore\n\n" +
	"## Dup\n\n## Dup\n\n```\n## Fenced Heading\n[fake](broken-in-fence.md)\n```\n"

// inDoc is the shell selftest's in.md: the fifteen links the gate
// judges, six broken and the rest clean.
var inDoc = []string{
	"# In Doc",
	"",
	"[good-file](target.md)",
	"[good-anchor](target.md#section-one)",
	"[good-dot](target.md#dotted-heading-v2)",
	"[good-same-file](#in-doc)",
	"[good-dup-1](target.md#dup-1)",
	"[bad-file](nope.md)",                           // line 8
	"[bad-anchor](target.md#missing-heading)",       // line 9
	"[bad-same-file](#nope)",                        // line 10
	"[bad-dup-2](target.md#dup-2)",                  // line 11
	"[fence-heading-ref](target.md#fenced-heading)", // line 12
	"`Evaluate[T](expr, opts...) Action[T]` must never parse as a link",
	"`span one` then [real-between-spans](target.md#missing-code-span) then `span two`", // line 14
	"[`ticked text`](target.md#section-one)",
}

// leg is one shape of the selftest, run on a tree of its own.
type leg struct {
	name string
	// body is the linking document below its heading.
	body string
	// target is what the one finding must name; empty when every link
	// of the body must stay clean.
	target string
	// line and col are where the finding lies when not at the first
	// link of the third line: a link after a closed fence, or one that
	// code spans cut before it moved left.
	line, col int
}

// legs are the shapes the shell selftest asserts: six that must break,
// the seven that must stay clean, and the two clean links it checks by
// their targets only.
var legs = []leg{
	{name: "missing file", body: "[bad-file](nope.md)", target: "nope.md"},
	{name: "bad anchor", body: "[bad-anchor](target.md#missing-heading)", target: "target.md#missing-heading"},
	{name: "bad same-file anchor", body: "[bad-same-file](#nope)", target: "#nope"},
	{name: "second duplicate of a heading", body: "[bad-dup-2](target.md#dup-2)", target: "target.md#dup-2"},
	{name: "a heading inside a fence", body: "[fence-heading-ref](target.md#fenced-heading)", target: "target.md#fenced-heading"},
	{name: "a real link between two code spans",
		body:   "`span one` then [real-between-spans](target.md#missing-code-span) then `span two`",
		target: "target.md#missing-code-span", col: 17},
	{name: "good anchor", body: "[good-anchor](target.md#section-one)"},
	{name: "punctuation dropped from the slug", body: "[good-dot](target.md#dotted-heading-v2)"},
	{name: "first duplicate of a heading", body: "[good-dup-1](target.md#dup-1)"},
	{name: "a link inside a fence", body: "```\n[fenced](broken-in-fence.md)\n```"},
	{name: "a generic invocation in code spans", body: "`Evaluate[T](expr, opts...) Action[T]` must never parse as a link"},
	{name: "a good link between two code spans",
		body: "`span one` then [good-between-spans](target.md#section-one) then `span two`"},
	{name: "a link whose text is ticked", body: "[`ticked text`](target.md#section-one)"},
	{name: "a file target", body: "[good-file](target.md)"},
	{name: "a same-file anchor", body: "[good-same-file](#in-doc)"},
}

// forms are the target forms the gate accepts or leaves alone, and the
// fence once closed.
var forms = []leg{
	{name: "a web link", body: "[site](https://example.invalid/nope.md)"},
	{name: "a mail link", body: "[mail](mailto:nope@example.invalid)"},
	{name: "an angle-bracketed target", body: "[doc](<target.md#section-one>)"},
	{name: "a percent-encoded path", body: "[x](with%20space.md#a-heading)"},
	{name: "a directory target", body: "[dir](subdir)"},
	{name: "a link after a closed fence", body: "```\n[quoted](nope.md)\n```\n[after](nope.md)",
		target: "nope.md", line: 6},
}

// TestLinkLegs runs every shape of the shell selftest on its own tree.
func TestLinkLegs(t *testing.T) {
	for _, tc := range legs {
		t.Run(tc.name, func(t *testing.T) {
			root := tree(t)
			write(t, root, "docs/todo/in.md", "# In Doc\n\n"+tc.body+"\n")
			report := run(t, root)
			if tc.target == "" {
				if len(report.Findings) != 0 {
					t.Fatalf("a link that must stay clean was reported: %s", messages(report.Findings))
				}
				if code := finding.ExitCode(report, nil); code != finding.ExitClean {
					t.Errorf("exit code %d, want %d", code, finding.ExitClean)
				}
				return
			}
			if len(report.Findings) != 1 {
				t.Fatalf("%d finding(s), want one for %s:\n%s", len(report.Findings), tc.target, messages(report.Findings))
			}
			assertBroken(t, report.Findings[0], "docs/todo/in.md", tc.line, tc.col, tc.target)
			if code := finding.ExitCode(report, nil); code != finding.ExitFindings {
				t.Errorf("exit code %d, want %d", code, finding.ExitFindings)
			}
		})
	}
}

// TestTargetForms runs the other target forms on a tree that holds the
// spaced document and the directory they name.
func TestTargetForms(t *testing.T) {
	root := tree(t)
	write(t, root, "docs/todo/with space.md", "# A Heading\n")
	mkdir(t, root, "docs/todo/subdir")
	for _, tc := range forms {
		t.Run(tc.name, func(t *testing.T) {
			write(t, root, "docs/todo/in.md", "# In Doc\n\n"+tc.body+"\n")
			report := run(t, root)
			if tc.target == "" {
				if len(report.Findings) != 0 {
					t.Fatalf("a link that must stay clean was reported: %s", messages(report.Findings))
				}
				return
			}
			if len(report.Findings) != 1 {
				t.Fatalf("%d finding(s), want one for %s:\n%s", len(report.Findings), tc.target, messages(report.Findings))
			}
			assertBroken(t, report.Findings[0], "docs/todo/in.md", tc.line, tc.col, tc.target)
		})
	}
}

// TestSelftestDocument runs the shell selftest's in.md whole: the six
// links break, each on its own line, and the rest of the document,
// fenced or not, stays clean.
func TestSelftestDocument(t *testing.T) {
	root := tree(t)
	write(t, root, "docs/todo/in.md", strings.Join(inDoc, "\n")+"\n")
	report := run(t, root)
	broken := []struct {
		line, col int
		target    string
	}{
		{8, 1, "nope.md"},
		{9, 1, "target.md#missing-heading"},
		{10, 1, "#nope"},
		{11, 1, "target.md#dup-2"},
		{12, 1, "target.md#fenced-heading"},
		{14, 17, "target.md#missing-code-span"},
	}
	if len(report.Findings) != len(broken) {
		t.Fatalf("%d finding(s), want %d:\n%s", len(report.Findings), len(broken), messages(report.Findings))
	}
	for i, want := range broken {
		assertBroken(t, report.Findings[i], "docs/todo/in.md", want.line, want.col, want.target)
	}
	if code := finding.ExitCode(report, nil); code != finding.ExitFindings {
		t.Errorf("exit code %d, want %d", code, finding.ExitFindings)
	}
}

// TestCleanTree is the selftest's positive control: a tree whose every
// link resolves, across two libraries, passes with exit code 0, and
// the quoted links of target.md count for nothing.
func TestCleanTree(t *testing.T) {
	root := tree(t)
	write(t, root, "docs/services/clean.md", "[fine](../todo/target.md#section-one)\n")
	report := run(t, root)
	if len(report.Findings) != 0 {
		t.Fatalf("a clean tree was reported: %s", messages(report.Findings))
	}
	if code := finding.ExitCode(report, nil); code != finding.ExitClean {
		t.Errorf("exit code %d, want %d", code, finding.ExitClean)
	}
}

// TestScope: every entry of the gate's list is read when it exists and
// only those. A hidden file, a file a level deeper, the inside of a
// directory named like a document, a frozen snapshot and a document
// nobody listed are not living docs.
func TestScope(t *testing.T) {
	root := t.TempDir()
	var want []string
	for _, entry := range livingDocs {
		file := entry
		if dir, ok := strings.CutSuffix(entry, "/*.md"); ok {
			file = dir + "/a.md"
		}
		write(t, root, file, "[x](nope.md)\n")
		want = append(want, file)
	}
	slices.Sort(want)
	listed := scope(root)
	slices.Sort(listed)
	if !slices.Equal(listed, want) {
		t.Fatalf("scope = %v, want %v", listed, want)
	}
	for _, file := range []string{
		"docs/agents/.hidden.md", "docs/agents/sub/b.md",
		"docs/status/2026-01-01_00-00_x.md", "docs/other.md", "notes.md",
	} {
		write(t, root, file, "[x](nope.md)\n")
	}
	mkdir(t, root, "docs/services/dir.md")
	write(t, root, "docs/services/dir.md/inner.md", "[x](nope.md)\n")
	var got []string
	for _, f := range run(t, root).Findings {
		got = append(got, f.Path)
	}
	if !slices.Equal(got, want) {
		t.Fatalf("findings at %v, want %v", got, want)
	}
}

// TestUnreadableDocument: a living doc the rule cannot read ends the
// run without a verdict. It is neither a pass nor a broken link.
func TestUnreadableDocument(t *testing.T) {
	if runtime.GOOS == "windows" || os.Geteuid() == 0 {
		t.Skip("the permissions of the file do not stop the reader here")
	}
	root := t.TempDir()
	write(t, root, "README.md", "[x](nope.md)\n")
	if err := os.Chmod(filepath.Join(root, "README.md"), 0); err != nil {
		t.Fatal(err)
	}
	report, err := rule.Run(rule.Context{Root: root}, []rule.Rule{registered(t)})
	if code := finding.ExitCode(report, err); code != finding.ExitError {
		t.Errorf("exit code %d, want %d (error %v)", code, finding.ExitError, err)
	}
	if !errors.Is(err, fs.ErrPermission) {
		t.Errorf("the error is not the unreadable file: %v", err)
	}
}

// TestShellGateParity runs the rule and scripts/check-doc-links.sh on a
// real checkout and compares what each reports, link by link, and the
// exit code. Opt in with SYSTEMNIX_LINT_DOCLINKS_GATE=<root>: a build
// sandbox has neither the script nor a checkout to compare against.
func TestShellGateParity(t *testing.T) {
	root := os.Getenv("SYSTEMNIX_LINT_DOCLINKS_GATE")
	if root == "" {
		t.Skip("set SYSTEMNIX_LINT_DOCLINKS_GATE to a checkout to compare with the shell gate")
	}
	if top, err := rule.Toplevel(root); err != nil || filepath.Clean(top) != filepath.Clean(root) {
		t.Skipf("%s is not the top level of a checkout (git said %q, %v)", root, top, err)
	}
	script := filepath.Join(root, "scripts", "check-doc-links.sh")
	if _, err := os.Stat(script); err != nil {
		t.Skipf("the shell gate is not at %s: %v", script, err)
	}
	cmd := exec.Command("bash", script)
	cmd.Dir = root
	out, err := cmd.Output()
	shellCode := 0
	if err != nil {
		var exit *exec.ExitError
		if !errors.As(err, &exit) || exit.ExitCode() > 1 {
			t.Fatalf("the shell gate did not run: %v\n%s", err, out)
		}
		shellCode = exit.ExitCode()
	}
	var want []string
	for line := range strings.SplitSeq(strings.TrimSpace(string(out)), "\n") {
		rest, ok := strings.CutPrefix(line, "BROKEN: ")
		if !ok {
			rest, ok = strings.CutPrefix(line, "BROKEN-ANCHOR: ")
		}
		if !ok {
			continue
		}
		file, target, _ := strings.Cut(rest, " -> ")
		target, _, _ = strings.Cut(target, " (no heading ")
		want = append(want, file+" -> "+target)
	}
	// The count of links is what the rule had to judge: a parity of two
	// empty runs over no document would prove nothing.
	listed := scope(root)
	if len(listed) == 0 {
		t.Fatalf("no living doc below %s", root)
	}
	links := 0
	for _, file := range listed {
		data, err := os.ReadFile(filepath.Join(root, file))
		if err != nil {
			t.Fatal(err)
		}
		links += len(linkRe.FindAll(data, -1))
	}
	report := run(t, root)
	t.Logf("%d living doc(s), %d link(s): %d finding(s), shell exit %d",
		len(listed), links, len(report.Findings), shellCode)
	var got []string
	for _, f := range report.Findings {
		_, message, _ := strings.Cut(f.Message, `Link to "`)
		target, _, _ := strings.Cut(message, `" is broken`)
		got = append(got, f.Path+" -> "+target)
	}
	slices.Sort(want)
	slices.Sort(got)
	if !slices.Equal(got, want) {
		t.Errorf("the rule and the shell gate disagree:\n rule:  %v\n shell: %v", got, want)
	}
	if code := finding.ExitCode(report, nil); code != shellCode {
		t.Errorf("exit code %d, the shell gate's is %d:\n%s", code, shellCode, out)
	}
}

// assertBroken checks one finding: a FAIL of the rule, at the link,
// naming the target. A zero line or column means the first link of the
// third line.
func assertBroken(t *testing.T, f finding.Finding, file string, line, col int, target string) {
	t.Helper()
	if f.Rule != id || f.Severity != finding.Fail {
		t.Errorf("finding %s of severity %s, want a %s of %s", f.Rule, f.Severity, finding.Fail, id)
	}
	if f.Path != file {
		t.Errorf("the finding is at %q, want %q", f.Path, file)
	}
	if line == 0 {
		line = 3
	}
	if col == 0 {
		col = 1
	}
	if f.Line != line || f.Col != col {
		t.Errorf("the finding is at %d:%d, want %d:%d", f.Line, f.Col, line, col)
	}
	if !strings.Contains(f.Message, `"`+target+`"`) {
		t.Errorf("the message %q does not name %q", f.Message, target)
	}
}

// messages lists what the findings say, one per line.
func messages(found []finding.Finding) string {
	var lines []string
	for _, f := range found {
		lines = append(lines, f.Path+" "+f.Message)
	}
	return strings.Join(lines, "\n")
}

// registered returns the rule as the registry holds it, under the name
// -rules selects.
func registered(t *testing.T) rule.Rule {
	t.Helper()
	r, ok := rule.ByName(Name)
	if !ok {
		t.Fatalf("%s is not registered", Name)
	}
	if r.Describe() == "" {
		t.Errorf("%s has no description", Name)
	}
	return r
}

// run runs the rule on root as the command does, through the registry
// and rule.Run.
func run(t *testing.T, root string) finding.Report {
	t.Helper()
	report, err := rule.Run(rule.Context{Root: root}, []rule.Rule{registered(t)})
	if err != nil {
		t.Fatalf("a broken link must never end the run: %v", err)
	}
	return report
}

// tree builds the selftest's directory: target.md in the todo library.
func tree(t *testing.T) string {
	t.Helper()
	root := t.TempDir()
	write(t, root, "docs/todo/target.md", targetDoc)
	return root
}

// write puts a document below root, with its directories.
func write(t *testing.T, root, file, text string) {
	t.Helper()
	mkdir(t, root, filepath.Dir(file))
	if err := os.WriteFile(filepath.Join(root, file), []byte(text), 0o644); err != nil {
		t.Fatal(err)
	}
}

// mkdir makes a directory below root, with its parents.
func mkdir(t *testing.T, root, dir string) {
	t.Helper()
	if err := os.MkdirAll(filepath.Join(root, dir), 0o755); err != nil {
		t.Fatal(err)
	}
}
