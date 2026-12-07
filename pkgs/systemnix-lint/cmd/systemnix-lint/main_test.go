package main

import (
	"errors"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"

	"github.com/larsartmann/systemnix/systemnix-lint/internal/finding"
	"github.com/larsartmann/systemnix/systemnix-lint/internal/rule"
	"github.com/larsartmann/systemnix/systemnix-lint/internal/selftest"
)

var probe = finding.Rule{ID: "SELFTEST", Name: "probe"}

// stub is a rule that returns what it was built with and reads nothing,
// or reports the root it was given.
type stub struct {
	name     string
	findings []finding.Finding
	err      error
	root     bool
}

var _ rule.Rule = stub{}

func (s stub) Name() string     { return s.name }
func (s stub) Describe() string { return "a rule written for the test" }
func (s stub) Run(ctx rule.Context) ([]finding.Finding, error) {
	if s.root {
		return []finding.Finding{finding.New(finding.Warn, probe, "root", 0, 0, ctx.Root, "")}, nil
	}
	return s.findings, s.err
}

func failing(path string) finding.Finding {
	return finding.New(finding.Fail, probe, path, 1, 1, "a defect that must block", "fix it")
}

func warning(path string) finding.Finding {
	return finding.New(finding.Warn, probe, path, 2, 1, "a defect that may wait", "later")
}

func emitting(name string, findings ...finding.Finding) rule.Rule {
	return stub{name: name, findings: findings}
}

func broken(name string) rule.Rule {
	return stub{name: name, err: errors.New("cannot read the file")}
}

// cli runs the command in dir with the given rules registered and
// returns its exit code and output.
func cli(t *testing.T, dir string, registered []rule.Rule, args ...string) (int, string, string) {
	t.Helper()
	t.Chdir(dir)
	var out, errOut strings.Builder
	code := execute(args, &out, &errOut, registered)
	return code, out.String(), errOut.String()
}

var exitCodeCases = []struct {
	name       string
	args       []string
	registered []rule.Rule
	code       int
	want       string // in stdout
	err        string // in stderr
}{
	{"no rule registered", nil, nil,
		finding.ExitClean, "systemnix-lint: 0 rules, 0 findings\n", ""},
	{"version", []string{"-version"}, nil,
		finding.ExitClean, "systemnix-lint " + finding.Version + "\n", ""},
	{"help", []string{"-h"}, nil,
		finding.ExitClean, "", "Usage of systemnix-lint:"},
	{"unknown flag", []string{"-strict"}, nil,
		finding.ExitError, "", "flag provided but not defined"},
	{"unexpected argument", []string{"lib.nix"}, nil,
		finding.ExitError, "", `unexpected argument "lib.nix"`},
	{"unknown rule", []string{"-rules", "nope"}, []rule.Rule{emitting("todo")},
		finding.ExitError, "", `unknown rule "nope" (registered: todo)`},
	{"unknown rule, none registered", []string{"-rules", "nope"}, nil,
		finding.ExitError, "", `unknown rule "nope": no rule is registered`},
	{"empty rule name", []string{"-rules", "todo,,"}, []rule.Rule{emitting("todo")},
		finding.ExitError, "", `-rules "todo,," has an empty name`},
	{"a rule that finds nothing", nil, []rule.Rule{emitting("empty")},
		finding.ExitClean, "systemnix-lint OK: 1 rule(s), 0 finding(s) fail the run, 0 warning(s)\n", ""},
	{"a FAIL finding", nil, []rule.Rule{emitting("fail", failing("a.nix"))},
		finding.ExitFindings, "a.nix:1:1  [SELFTEST probe]\n  a defect that must block\n  fix: fix it\n" +
			"systemnix-lint FAIL: 1 rule(s), 1 finding(s) fail the run, 0 warning(s)\n", ""},
	{"only WARN findings", nil, []rule.Rule{emitting("warn", warning("a.nix"))},
		finding.ExitClean, "warnings that do not fail the run (1):\n  a.nix:2:1  [SELFTEST probe] a defect that may wait\n" +
			"systemnix-lint OK: 1 rule(s), 0 finding(s) fail the run, 1 warning(s)\n", ""},
	{"a rule that cannot run", nil, []rule.Rule{broken("broken")},
		finding.ExitError, "", "systemnix-lint: rule broken: cannot read the file\n"},
	{"-rules selects each named rule once", []string{"-rules", "warn, fail ,warn"},
		[]rule.Rule{emitting("fail", failing("a.nix")), emitting("warn", warning("b.nix"))},
		finding.ExitFindings, "systemnix-lint FAIL: 2 rule(s), 1 finding(s) fail the run, 1 warning(s)\n", ""},
	{"selftest", []string{"-selftest"}, nil,
		finding.ExitClean, " 0 failed\n", ""},
}

func TestExitCodes(t *testing.T) {
	for _, tc := range exitCodeCases {
		t.Run(tc.name, func(t *testing.T) {
			code, out, errOut := cli(t, t.TempDir(), tc.registered, tc.args...)
			if code != tc.code {
				t.Fatalf("exit code %d, want %d\nstdout:\n%s\nstderr:\n%s", code, tc.code, out, errOut)
			}
			if tc.want != "" && !strings.Contains(out, tc.want) {
				t.Fatalf("stdout lacks %q:\n%s", tc.want, out)
			}
			if tc.err != "" && !strings.Contains(errOut, tc.err) {
				t.Fatalf("stderr lacks %q:\n%s", tc.err, errOut)
			}
		})
	}
}

// TestNoRuleRegisteredPrintsOneLine: nothing was judged, so the report
// says so and prints no verdict.
func TestNoRuleRegisteredPrintsOneLine(t *testing.T) {
	code, out, errOut := cli(t, t.TempDir(), nil)
	if code != finding.ExitClean || out != "systemnix-lint: 0 rules, 0 findings\n" || errOut != "" {
		t.Fatalf("code %d, stdout %q, stderr %q", code, out, errOut)
	}
}

// TestTheRootDefaultsToTheWorkingDirectory: outside a checkout the root
// is the working directory.
func TestTheRootDefaultsToTheWorkingDirectory(t *testing.T) {
	dir := t.TempDir()
	t.Chdir(dir)
	if _, err := rule.Toplevel("."); err == nil {
		t.Skip("the temporary directory lies in a git checkout")
	}
	want, err := filepath.EvalSymlinks(dir)
	if err != nil {
		t.Fatal(err)
	}
	code, out, errOut := cli(t, dir, []rule.Rule{stub{name: "root", root: true}})
	if text := "  root  [SELFTEST probe] " + want + "\n"; code != finding.ExitClean || !strings.Contains(out, text) {
		t.Fatalf("code %d, out %q, err %q: want the line %q", code, out, errOut, text)
	}
}

// TestTheRootDefaultsToTheGitToplevel: from a subdirectory of a checkout
// the root is the checkout.
func TestTheRootDefaultsToTheGitToplevel(t *testing.T) {
	root := checkout(t, "a.nix")
	sub := filepath.Join(root, "sub")
	if err := os.Mkdir(sub, 0o755); err != nil {
		t.Fatal(err)
	}
	want, err := filepath.EvalSymlinks(root)
	if err != nil {
		t.Fatal(err)
	}
	code, out, errOut := cli(t, sub, []rule.Rule{stub{name: "root", root: true}})
	if text := "  root  [SELFTEST probe] " + want + "\n"; code != finding.ExitClean || !strings.Contains(out, text) {
		t.Fatalf("code %d, out %q, err %q: want the line %q", code, out, errOut, text)
	}
}

// TestRootIsNotADirectoryIsNoVerdict.
func TestRootIsNotADirectoryIsNoVerdict(t *testing.T) {
	dir := t.TempDir()
	if err := os.WriteFile(filepath.Join(dir, "flake.nix"), []byte("{ }"), 0o644); err != nil {
		t.Fatal(err)
	}
	code, _, errOut := cli(t, dir, nil, "-root", "flake.nix")
	if code != finding.ExitError || !strings.Contains(errOut, "is not a directory") {
		t.Fatalf("code %d, stderr %q", code, errOut)
	}
}

// TestStagedOutsideACheckoutIsNoVerdict: there is no commit to judge.
func TestStagedOutsideACheckoutIsNoVerdict(t *testing.T) {
	dir := t.TempDir()
	code, _, errOut := cli(t, dir, nil, "-staged", "-root", dir)
	want := "systemnix-lint: root " + dir + " is not a git checkout, so there is no staged commit to judge\n"
	if code != finding.ExitError || errOut != want {
		t.Fatalf("code %d, stderr %q, want %q", code, errOut, want)
	}
}

// TestStagedScopeFromTheCommandLine: only a finding on a staged path
// fails the commit.
func TestStagedScopeFromTheCommandLine(t *testing.T) {
	root := checkout(t, "a.nix", "b.nix")
	git(t, root, "-c", "user.name=t", "-c", "user.email=t@example.invalid", "commit", "-q", "-m", "base")
	if err := os.WriteFile(filepath.Join(root, "a.nix"), []byte("{ x = 1; }\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	git(t, root, "add", "a.nix")

	code, out, _ := cli(t, root, []rule.Rule{emitting("fail", failing("a.nix"))}, "-staged")
	want := "systemnix-lint FAIL (staged): 1 rule(s), 1 finding(s) this commit must fix, 0 already in the tree, 0 warning(s)\n"
	if code != finding.ExitFindings || !strings.Contains(out, want) {
		t.Fatalf("code %d, out %q", code, out)
	}
	code, out, _ = cli(t, root, []rule.Rule{emitting("fail", failing("b.nix"))}, "-staged")
	want = "already in the tree, not caused by this commit (1):\n  b.nix  [SELFTEST probe] a defect that must block\n"
	if code != finding.ExitClean || !strings.Contains(out, want) {
		t.Fatalf("code %d, out %q", code, out)
	}
}

// checkout makes a git checkout below a fresh directory that holds the
// given files, all staged.
func checkout(t *testing.T, files ...string) string {
	t.Helper()
	if _, err := exec.LookPath("git"); err != nil {
		t.Skip("git is not installed")
	}
	root := t.TempDir()
	git(t, root, "-c", "init.defaultBranch=main", "init", "-q")
	for _, name := range files {
		full := filepath.Join(root, filepath.FromSlash(name))
		if err := os.MkdirAll(filepath.Dir(full), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(full, []byte("{ }\n"), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	git(t, root, "add", "-A")
	return root
}

// git runs git in dir with the configuration of the user left out and
// an identity set, so that a commit needs no setup.
func git(t *testing.T, dir string, args ...string) {
	t.Helper()
	cmd := exec.Command("git", append([]string{"-C", dir}, args...)...)
	cmd.Env = append(os.Environ(),
		"GIT_CONFIG_GLOBAL=/dev/null", "GIT_CONFIG_NOSYSTEM=1",
		"GIT_AUTHOR_NAME=t", "GIT_AUTHOR_EMAIL=t@example.invalid",
		"GIT_COMMITTER_NAME=t", "GIT_COMMITTER_EMAIL=t@example.invalid")
	if out, err := cmd.CombinedOutput(); err != nil {
		t.Fatalf("git %s: %v\n%s", strings.Join(args, " "), err, out)
	}
}

type closedPipe struct{ err error }

func (w closedPipe) Write([]byte) (int, error) { return 0, w.err }

// TestAFailedWriteIsAnErrorExit: a report that never reached the reader
// must not look like a pass.
func TestAFailedWriteIsAnErrorExit(t *testing.T) {
	t.Chdir(t.TempDir())
	if code := execute(nil, closedPipe{errors.New("closed pipe")}, &strings.Builder{}, nil); code != finding.ExitError {
		t.Fatalf("a report that could not be written exits %d, want %d", code, finding.ExitError)
	}
	if code := execute(nil, &strings.Builder{}, closedPipe{errors.New("closed pipe")}, nil); code != finding.ExitClean {
		t.Fatalf("stderr is not written on a clean run, so its failure must not matter: exit %d", code)
	}
}
