package rule

import (
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"reflect"
	"slices"
	"strings"
	"testing"

	"github.com/larsartmann/systemnix/systemnix-lint/internal/finding"
)

var probe = finding.Rule{ID: "SNL001", Name: "probe"}

// fake is a rule that returns what it was built with and reads nothing.
type fake struct {
	name     string
	findings []finding.Finding
	err      error
}

func (f fake) Name() string                           { return f.name }
func (f fake) Describe() string                       { return "a rule written for the test" }
func (f fake) Run(Context) ([]finding.Finding, error) { return f.findings, f.err }

// newRegistry is a registry that holds a rule under every name.
func newRegistry(names ...string) *registry {
	reg := &registry{}
	for _, name := range names {
		reg.add(fake{name: name})
	}
	return reg
}

// names lists the rules by name.
func names(rules []Rule) []string {
	out := make([]string, len(rules))
	for i, r := range rules {
		out[i] = r.Name()
	}
	return out
}

// paths lists the findings by path.
func paths(findings []finding.Finding) []string {
	out := make([]string, len(findings))
	for i, f := range findings {
		out[i] = f.Path
	}
	return out
}

func TestRegistryKeepsItsRulesSortedByName(t *testing.T) {
	t.Parallel()
	reg := newRegistry("todo", "docs", "buildcache", "secrets")
	want := []string{"buildcache", "docs", "secrets", "todo"}
	if got := names(reg.rules); !reflect.DeepEqual(got, want) {
		t.Fatalf("registered order %v, want %v", got, want)
	}
	for _, name := range want {
		if r, ok := reg.byName(name); !ok || r.Name() != name {
			t.Fatalf("ByName(%q) = %v, %v", name, r, ok)
		}
	}
	if r, ok := reg.byName("nixsrc"); ok {
		t.Fatalf("ByName found a rule that was never registered: %v", r)
	}
}

func TestRegisterPanicsOnADuplicateName(t *testing.T) {
	t.Parallel()
	assertPanics(t, "two rules are named todo", func() { newRegistry("todo", "docs", "todo") })
}

func TestRegisterPanicsOnAnEmptyName(t *testing.T) {
	t.Parallel()
	assertPanics(t, "a rule needs a name", func() { newRegistry("todo", "") })
}

// assertPanics fails unless run panics with a message that contains want.
func assertPanics(t *testing.T, want string, run func()) {
	t.Helper()
	defer func() {
		r := recover()
		if r == nil || !strings.Contains(fmt.Sprint(r), want) {
			t.Fatalf("panic %v, want one that says %q", r, want)
		}
	}()
	run()
}

// TestThePackageRegistryHoldsWhatRegisterAdds covers Register, All and
// ByName over the registry of the process.
func TestThePackageRegistryHoldsWhatRegisterAdds(t *testing.T) {
	const name = "package-level-probe"
	Register(fake{name: name})
	all := All()
	if got := names(all); !slices.Contains(got, name) || !slices.IsSorted(got) {
		t.Fatalf("All() = %v, want it to hold %s in name order", got, name)
	}
	all[len(all)-1] = nil
	if r, ok := ByName(name); !ok || r == nil || r.Name() != name {
		t.Fatalf("ByName(%q) = %v, %v: All() must hand out a copy", name, r, ok)
	}
	if _, ok := ByName("never-registered"); ok {
		t.Fatal("ByName found a rule that was never registered")
	}
}

func TestRunMergesTheFindingsOfEveryRuleSorted(t *testing.T) {
	t.Parallel()
	late := finding.New(finding.Fail, probe, "b.nix", 0, 0, "second", "")
	early := finding.New(finding.Fail, probe, "a.nix", 3, 1, "first", "")
	rules := []Rule{fake{name: "late", findings: []finding.Finding{late}}, fake{name: "early", findings: []finding.Finding{early}}}
	report, err := Run(Context{Root: "/repo"}, rules)
	if err != nil {
		t.Fatal(err)
	}
	header := report.Tool == finding.ToolName && report.Version == finding.Version &&
		report.Scope == finding.ScopeTree && report.Rules == 2 && !report.OK()
	if !header {
		t.Fatalf("report header: %+v", report)
	}
	if got := paths(report.Findings); !reflect.DeepEqual(got, []string{"a.nix", "b.nix"}) {
		t.Fatalf("findings %v, want them merged and sorted", got)
	}
}

func TestRunEndsAtARuleThatCannotRun(t *testing.T) {
	t.Parallel()
	cause := errors.New("cannot read a.nix")
	rules := []Rule{fake{name: "first"}, fake{name: "broken", err: cause}, fake{name: "never"}}
	report, err := Run(Context{}, rules)
	if !errors.Is(err, cause) || !strings.HasPrefix(err.Error(), "rule broken: ") {
		t.Fatalf("a rule that cannot run ends the run with its error: %v", err)
	}
	if code := finding.ExitCode(report, err); code != finding.ExitError {
		t.Fatalf("exit code %d, want %d", code, finding.ExitError)
	}
}

func TestRunMarksAStagedPathAsPartOfTheDiff(t *testing.T) {
	t.Parallel()
	in := finding.New(finding.Fail, probe, "a.nix", 1, 1, "changed", "")
	out := finding.New(finding.Fail, probe, "b.nix", 1, 1, "untouched", "")
	r := fake{name: "probe", findings: []finding.Finding{in, out}}
	ctx := Context{Staged: true, StagedPaths: []string{"a.nix", "gone.nix"}}
	report, err := Run(ctx, []Rule{r})
	if err != nil || report.Scope != finding.ScopeStaged {
		t.Fatalf("scope %q, err %v", report.Scope, err)
	}
	if !report.Findings[0].InDiff || report.Findings[1].InDiff {
		t.Fatalf("only the finding on a staged path is part of the diff: %+v", report.Findings)
	}
	if r.findings[0].InDiff {
		t.Fatal("Run marked the rule's own finding, so a second run would judge differently")
	}
	if finding.ExitCode(report, nil) != finding.ExitFindings {
		t.Fatalf("a FAIL finding on a staged path fails the staged run: %+v", report)
	}
}

var statusCases = []struct {
	name  string
	out   string
	want  []string
	error string
}{
	{"nothing staged", "", nil, ""},
	{"added, modified and deleted", "A\000a.nix\000M\000b.nix\000D\000c.nix\000", []string{"a.nix", "b.nix", "c.nix"}, ""},
	{"a rename counts under its new name", "R100\000old.nix\000new.nix\000", []string{"new.nix"}, ""},
	{"a copy counts under its new name", "C75\000old.nix\000copy.nix\000", []string{"copy.nix"}, ""},
	{"an unmerged path", "U\000both.nix\000", nil, "unmerged path"},
	{"a truncated rename", "R100\000old.nix\000", nil, "truncated rename"},
	{"a status without a path", "M\000", nil, "without a status and a path"},
	{"an empty status", "\000a.nix\000", nil, "without a status and a path"},
}

func TestParseStatus(t *testing.T) {
	t.Parallel()
	for _, tc := range statusCases {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			got, err := parseStatus([]byte(tc.out))
			switch {
			case tc.error != "":
				if err == nil || !strings.Contains(err.Error(), tc.error) {
					t.Fatalf("error %v, want one that says %q", err, tc.error)
				}
			case err != nil || !reflect.DeepEqual(got, tc.want):
				t.Fatalf("paths %v, %v; want %v", got, err, tc.want)
			}
		})
	}
}

func TestStagedPathsOutsideACheckout(t *testing.T) {
	t.Parallel()
	root := t.TempDir()
	_, err := StagedPaths(root)
	want := "is not a git checkout, so there is no staged commit to judge"
	if err == nil || !strings.Contains(err.Error(), want) {
		t.Fatalf("outside a checkout there is no staged commit: %v", err)
	}
}

func TestStagedPathsInACheckout(t *testing.T) {
	if _, err := exec.LookPath("git"); err != nil {
		t.Skip("git is not installed")
	}
	root := t.TempDir()
	git(t, root, "-c", "init.defaultBranch=main", "init", "-q")
	for _, name := range []string{"b.nix", "dir/a.nix"} {
		full := filepath.Join(root, filepath.FromSlash(name))
		if err := os.MkdirAll(filepath.Dir(full), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(full, []byte("{ }\n"), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	git(t, root, "add", "-A")
	paths, err := StagedPaths(root)
	if want := []string{"b.nix", "dir/a.nix"}; err != nil || !reflect.DeepEqual(paths, want) {
		t.Fatalf("staged paths %v, %v; want %v", paths, err, want)
	}
}

// git runs git in dir with the configuration of the user left out.
func git(t *testing.T, dir string, args ...string) {
	t.Helper()
	cmd := exec.Command("git", append([]string{"-C", dir}, args...)...)
	cmd.Env = append(os.Environ(), "GIT_CONFIG_GLOBAL=/dev/null", "GIT_CONFIG_NOSYSTEM=1")
	if out, err := cmd.CombinedOutput(); err != nil {
		t.Fatalf("git %s: %v\n%s", strings.Join(args, " "), err, out)
	}
}
