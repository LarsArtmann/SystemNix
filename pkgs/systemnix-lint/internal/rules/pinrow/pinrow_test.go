package pinrow

import (
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/larsartmann/systemnix/systemnix-lint/internal/finding"
	"github.com/larsartmann/systemnix/systemnix-lint/internal/rule"
)

// inherited is the git environment a commit hook exports. A scratch
// repository built under an inherited GIT_DIR or GIT_INDEX_FILE builds
// itself in the wrong place — `git -C <tmpdir>` does NOT override an
// inherited GIT_DIR — so every fixture scrubs the environment first, as
// the shell selftest's unset does.
var inherited = []string{
	"GIT_INDEX_FILE", "GIT_DIR", "GIT_WORK_TREE", "GIT_COMMON_DIR",
	"GIT_OBJECT_DIRECTORY", "GIT_ALTERNATE_OBJECT_DIRECTORIES",
	"GIT_NAMESPACE",
}

// unsetGitEnv removes the inherited git environment for the body of the
// test; t.Setenv registers putting the original state back when the test
// ends. t.Setenv alone cannot do this: it can only set, and set-but-empty
// is not unset — git reads an empty GIT_INDEX_FILE as an index path of ""
// and git add dies on it — so the variable is really removed after
// t.Setenv has registered the restore.
func unsetGitEnv(t *testing.T) {
	t.Helper()
	for _, name := range inherited {
		t.Setenv(name, "")
		if err := os.Unsetenv(name); err != nil {
			t.Fatal(err)
		}
	}
}

// leg is one scenario of the shell gate, run through the registry and
// rule.Run as the command runs it, on a repository of its own.
type leg struct {
	name string
	// repo builds the repository with its index and commit dates the
	// way the scenario needs them.
	repo func(t *testing.T) string
	// warns is how many WARN findings the run must report.
	warns int
	// verify is an optional check of what the warnings say.
	verify func(t *testing.T, root string, findings []finding.Finding)
}

// legs rebuild the four scenarios the shell gate separates: the row
// rewritten twice inside 24 hours warns, a row last touched two days
// ago stays silent, a comment-only staged edit stays silent, and an
// unstaged working tree stays silent.
var legs = []leg{
	{name: "a row rewritten twice inside 24 hours warns twice",
		repo: rewrittenTwice, warns: 2, verify: namesRowAndCommit},
	{name: "a row untouched for two days, then edited, stays silent",
		repo: staleRow, warns: 0},
	{name: "a comment-only staged edit stays silent",
		repo: commentOnly, warns: 0},
	{name: "the file not staged at all stays silent",
		repo: notStaged, warns: 0},
}

// TestStagedPinAuditLegs runs every scenario on its own scratch
// repository and holds the rule to WARN-only, fail-open and exit clean.
func TestStagedPinAuditLegs(t *testing.T) {
	for _, tc := range legs {
		t.Run(tc.name, func(t *testing.T) {
			unsetGitEnv(t)
			root := tc.repo(t)
			report, err := rule.Run(rule.Context{Root: root}, []rule.Rule{registered(t)})
			if err != nil {
				t.Fatalf("the rule must never abort the run, got %v", err)
			}
			var warns int
			var messages []string
			for _, f := range report.Findings {
				if f.Severity != finding.Warn {
					t.Fatalf("a %s finding, want only WARN: %s", f.Severity, f.Message)
				}
				if f.Path != File {
					t.Errorf("the finding is at %q, want %q", f.Path, File)
				}
				warns++
				messages = append(messages, f.Message)
			}
			all := strings.Join(messages, "\n")
			if code := finding.ExitCode(report, nil); code != finding.ExitClean {
				t.Errorf("exit code %d, want %d (a WARN never fails):\n%s", code, finding.ExitClean, all)
			}
			if warns != tc.warns {
				t.Errorf("%d WARN finding(s), want %d:\n%s", warns, tc.warns, all)
			}
			if tc.verify != nil {
				tc.verify(t, root, report.Findings)
			}
		})
	}
}

// namesRowAndCommit checks the warnings of the rewritten row: each must
// name the row and the short hash of the prior commit the pickaxe found,
// the one commit inside the window.
func namesRowAndCommit(t *testing.T, root string, findings []finding.Finding) {
	t.Helper()
	if len(findings) == 0 {
		t.Fatal("no findings to check")
	}
	short := strings.TrimSpace(git(t, root, nil, "rev-parse", "--short", "HEAD"))
	for _, f := range findings {
		if !strings.Contains(f.Message, "'alpha'") {
			t.Errorf("the warning does not name the row: %s", f.Message)
		}
		if !strings.Contains(f.Message, short) {
			t.Errorf("the warning does not name the prior commit %s: %s", short, f.Message)
		}
	}
}

// registered returns the rule as the registry holds it, under the name
// -rules selects.
func registered(t *testing.T) rule.Rule {
	t.Helper()
	r, ok := rule.ByName(Name)
	if !ok {
		t.Fatalf("%s is not registered", Name)
	}
	return r
}

// seedRows is the two-row allowlist every fixture starts from.
const seedRows = "  alpha = \"old reason\";\n  beta = \"old reason\";\n"

// rewrittenTwice seeds alpha and beta two days ago, rewrites alpha's
// reason now — the first replacement — and stages a second rewrite. Both
// row lines of the staged diff (the removed and the added one) pickaxe to
// the commit of the first rewrite, inside the window: two warnings.
func rewrittenTwice(t *testing.T) string {
	t.Helper()
	root := initRepo(t)
	stage(t, root, seedRows)
	commit(t, root, "seed the allowlist", time.Now().Add(-48*time.Hour))
	stage(t, root, "  alpha = \"new reason\";\n  beta = \"old reason\";\n")
	commit(t, root, "rewrite alpha's reason", time.Now())
	stage(t, root, "  alpha = \"newest reason\";\n  beta = \"old reason\";\n")
	return root
}

// staleRow seeds alpha two days ago and stages a rewrite now: the only
// commit that ever touched the row lies outside the 24h window, so the
// rewrite stays silent.
func staleRow(t *testing.T) string {
	t.Helper()
	root := initRepo(t)
	stage(t, root, seedRows)
	commit(t, root, "seed the allowlist", time.Now().Add(-48*time.Hour))
	stage(t, root, "  alpha = \"new reason\";\n  beta = \"old reason\";\n")
	return root
}

// commentOnly stages nothing but an added comment line; no row line is
// touched, so no name is pickaxed and the edit stays silent.
func commentOnly(t *testing.T) string {
	t.Helper()
	root := initRepo(t)
	stage(t, root, "# allowlist of pinned inputs\n  alpha = \"old reason\";\n")
	commit(t, root, "seed the allowlist", time.Now().Add(-48*time.Hour))
	stage(t, root, "# allowlist of pinned inputs\n# evidence reviewed 2026-12-07\n  alpha = \"old reason\";\n")
	return root
}

// notStaged rewrites the working copy but stages nothing: the gate's
// name-only check finds no staged change and the rule never diffs.
func notStaged(t *testing.T) string {
	t.Helper()
	root := initRepo(t)
	stage(t, root, seedRows)
	commit(t, root, "seed the allowlist", time.Now().Add(-48*time.Hour))
	write(t, root, "  alpha = \"working-tree reason\";\n  beta = \"old reason\";\n")
	return root
}

// initRepo makes a scratch checkout with a git identity: t.TempDir with
// a real git init, as the shell selftest builds its fixture.
func initRepo(t *testing.T) string {
	t.Helper()
	root := t.TempDir()
	git(t, root, nil, "init", "-q")
	git(t, root, nil, "config", "user.name", "pinrow-test")
	git(t, root, nil, "config", "user.email", "pinrow-test@invalid")
	return root
}

// stage overwrites the pin-audit file and adds it, committing nothing.
func stage(t *testing.T, root, content string) {
	t.Helper()
	write(t, root, content)
	git(t, root, nil, "add", File)
}

// write overwrites the pin-audit file, staged or not.
func write(t *testing.T, root, content string) {
	t.Helper()
	path := filepath.Join(root, filepath.FromSlash(File))
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, []byte(content), 0o644); err != nil {
		t.Fatal(err)
	}
}

// commit commits what is staged with both dates pinned to when:
// GIT_AUTHOR_DATE and GIT_COMMITTER_DATE are the dates git log --since
// filters on, and --date pins the author date for good measure.
func commit(t *testing.T, root, message string, when time.Time) {
	t.Helper()
	at := stamp(when)
	env := []string{"GIT_AUTHOR_DATE=" + at, "GIT_COMMITTER_DATE=" + at}
	git(t, root, env, "commit", "--date="+at, "-m", message)
}

// stamp renders when the way the shell selftest does: strict ISO with a
// numeric zone, the only form GIT_AUTHOR_DATE takes — an approxidate
// string ("2 days ago") is fatal 128 there, so no shortcut here.
func stamp(when time.Time) string { return when.UTC().Format("2006-01-02T15:04:05-0700") }

// git runs one git command in the checkout at root with env added to the
// process environment and fails the test on any error.
func git(t *testing.T, root string, env []string, args ...string) string {
	t.Helper()
	cmd := exec.Command("git", args...)
	cmd.Dir = root
	cmd.Env = append(os.Environ(), env...)
	out, err := cmd.CombinedOutput()
	if err != nil {
		t.Fatalf("git %s: %v\n%s", strings.Join(args, " "), err, out)
	}
	return string(out)
}
