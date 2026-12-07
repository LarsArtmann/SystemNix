package todobulk

import (
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"testing"

	"github.com/larsartmann/systemnix/systemnix-lint/internal/finding"
	"github.com/larsartmann/systemnix/systemnix-lint/internal/rule"
)

// leg is one case, run through the registry and rule.Run as the command
// runs it, on a repository of its own.
type leg struct {
	name string
	// repo builds the repository the rule runs on.
	repo func(t *testing.T) string
	// env is set for the run; TODO_BULK_HARVEST_OK is set to what it
	// holds for the key, else to empty, which the rule reads as unset.
	env map[string]string
	// code is the exit code of the run.
	code int
	// fails and warns count the findings by severity.
	fails int
	warns int
	// text is what the message of a finding must contain.
	text string
	// staged is what the index must hold before the run: the lines the
	// commit adds to and removes from the queue, by numstat. It proves a
	// passing leg staged what it says and did not pass on a git error.
	staged [2]int
}

// legs rebuilds every leg the shell gate's selftest asserts, then the
// legs that pin removals and the fail-open.
var legs = []leg{
	{name: "no staged queue change passes", repo: queue(),
		code: finding.ExitClean},
	{name: "exactly 50 staged open rows pass", repo: queue(adds(50, " ", 1)),
		code: finding.ExitClean, staged: [2]int{50, 0}},
	{name: "51 staged open rows fail with the count and the limit", repo: queue(adds(51, " ", 1)),
		code: finding.ExitFindings, fails: 1, staged: [2]int{51, 0},
		text: "51 staged open rows in TODO_LIST.md exceed the limit of 50"},
	{name: "the owner override passes and names itself", repo: queue(adds(51, " ", 1)),
		env:  map[string]string{Override: "1"},
		code: finding.ExitClean, warns: 1, text: Override, staged: [2]int{51, 0}},
	{name: "ticked rows never count", repo: queue(adds(51, "x", 1)),
		code: finding.ExitClean, staged: [2]int{51, 0}},
	{name: "removed rows never offset added ones, and a small addition passes",
		repo: queue(removeHead, adds(3, " ", 1)),
		code: finding.ExitClean, staged: [2]int{3, 6}},
	{name: "51 open rows added next to six removed lines still fail: removals never offset",
		repo: queue(removeHead, adds(51, " ", 1)),
		code: finding.ExitFindings, fails: 1, staged: [2]int{51, 6},
		text: "51 staged open rows in TODO_LIST.md exceed the limit of 50"},
	{name: "two adds of 30 rows each are 60 staged rows and fail",
		repo: queue(adds(30, " ", 1), adds(30, " ", 31)),
		code: finding.ExitFindings, fails: 1, staged: [2]int{60, 0},
		text: "60 staged open rows in TODO_LIST.md exceed the limit of 50"},
	{name: "no git repository passes", repo: noCheckout,
		code: finding.ExitClean},
	{name: "git not installed passes",
		repo: func(t *testing.T) string { return t.TempDir() },
		env:  map[string]string{"PATH": ""},
		code: finding.ExitClean},
	{name: "a repository without a HEAD counts what the first commit stages",
		repo: unborn(adds(51, " ", 1)),
		code: finding.ExitFindings, fails: 1, staged: [2]int{53, 0},
		text: "51 staged open rows in TODO_LIST.md exceed the limit of 50"},
}

// TestStagedQueueLegs runs every leg on its own scratch repository.
func TestStagedQueueLegs(t *testing.T) {
	for _, tc := range legs {
		t.Run(tc.name, func(t *testing.T) {
			unsetGitEnv(t)
			root := tc.repo(t)
			t.Setenv(Override, tc.env[Override])
			for name, value := range tc.env {
				t.Setenv(name, value)
			}
			if _, err := rule.Toplevel(root); err == nil {
				if added, removed := stagedLines(t, root); added != tc.staged[0] || removed != tc.staged[1] {
					t.Fatalf("the index holds %d added and %d removed line(s), want %d and %d",
						added, removed, tc.staged[0], tc.staged[1])
				}
			}
			report, err := rule.Run(rule.Context{Root: root}, []rule.Rule{registered(t)})
			if err != nil {
				t.Fatalf("the rule must never abort the run, got %v", err)
			}
			var fails, warns int
			var messages []string
			for _, f := range report.Findings {
				switch f.Severity {
				case finding.Fail:
					fails++
				case finding.Warn:
					warns++
				default:
					t.Fatalf("a severity no report can grade: %q", f.Severity)
				}
				if f.Path != Queue {
					t.Errorf("the finding is at %q, want %q", f.Path, Queue)
				}
				messages = append(messages, f.Message)
			}
			all := strings.Join(messages, "\n")
			if code := finding.ExitCode(report, nil); code != tc.code {
				t.Errorf("exit code %d, want %d:\n%s", code, tc.code, all)
			}
			if fails != tc.fails || warns != tc.warns {
				t.Errorf("%d FAIL and %d WARN finding(s), want %d and %d:\n%s",
					fails, warns, tc.fails, tc.warns, all)
			}
			if tc.text != "" && !strings.Contains(all, tc.text) {
				t.Errorf("no message names %q:\n%s", tc.text, all)
			}
		})
	}
}

// TestStagedScope: the finding comes out of the staged diff, so the
// commit owes it whether or not the run lists the queue among the staged
// paths.
func TestStagedScope(t *testing.T) {
	unsetGitEnv(t)
	t.Setenv(Override, "")
	root := queue(adds(51, " ", 1))(t)
	for _, paths := range [][]string{nil, {Queue}} {
		ctx := rule.Context{Root: root, Staged: true, StagedPaths: paths}
		report, err := rule.Run(ctx, []rule.Rule{registered(t)})
		if code := finding.ExitCode(report, err); code != finding.ExitFindings {
			t.Errorf("staged paths %v: exit code %d, want %d (error %v)", paths, code, finding.ExitFindings, err)
		}
	}
}

// registered returns the rule as the registry holds it, under the name
// -rules selects.
func registered(t *testing.T) rule.Rule {
	t.Helper()
	r, ok := rule.ByName("todo-bulk")
	if !ok {
		t.Fatal("todo-bulk is not registered")
	}
	return r
}

// inherited is the git environment a commit hook exports. GIT_INDEX_FILE
// names the index being committed: inherited by a scratch repository, git
// add writes the scratch queue into THAT index and the scratch commits
// die on objects the scratch object store never had, so every selftest
// leg through the hook failed with a bogus count (2026-11-26). An empty
// value is no unset: git then reads an empty index, shows the queue as
// deleted and counts nothing. Each variable is therefore removed for real
// and put back when the test ends.
var inherited = []string{
	"GIT_INDEX_FILE", "GIT_DIR", "GIT_WORK_TREE", "GIT_COMMON_DIR",
	"GIT_OBJECT_DIRECTORY", "GIT_ALTERNATE_OBJECT_DIRECTORIES",
	"GIT_NAMESPACE", "GIT_INDEX_VERSION", "GIT_PREFIX",
}

// unsetGitEnv removes the inherited git environment, as the shell
// selftest does, and restores it when the test ends.
func unsetGitEnv(t *testing.T) {
	t.Helper()
	for _, name := range inherited {
		value, set := os.LookupEnv(name)
		if !set {
			continue
		}
		if err := os.Unsetenv(name); err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { _ = os.Setenv(name, value) })
	}
}

// stagedLines counts the lines the index adds to and removes from the
// queue, by numstat: the premise of a leg, read apart from the rule.
func stagedLines(t *testing.T, root string) (added, removed int) {
	t.Helper()
	out, err := exec.Command("git", "-C", root, "diff", "--cached", "--numstat", "--", Queue).Output()
	if err != nil {
		t.Fatalf("git diff --cached --numstat: %v", err)
	}
	fields := strings.Fields(string(out))
	if len(fields) == 0 {
		return 0, 0
	}
	if len(fields) < 3 {
		t.Fatalf("git printed no numstat line: %q", out)
	}
	added, err = strconv.Atoi(fields[0])
	if err != nil {
		t.Fatal(err)
	}
	removed, err = strconv.Atoi(fields[1])
	if err != nil {
		t.Fatal(err)
	}
	return added, removed
}

// step is one change a leg stages in the queue of its scratch checkout.
type step func(t *testing.T, root string)

// queue builds the scratch repository of the shell selftest, the queue
// with its title and ten base rows in one commit, and stages the steps.
func queue(steps ...step) func(t *testing.T) string {
	return func(t *testing.T) string {
		root := initRepo(t)
		writeQueue(t, root, "# Queue\n\n"+rows(" ", "Base row", 1, 10))
		git(t, root, "add", Queue)
		git(t, root, "commit", "-q", "-m", "base queue")
		stage(t, root, steps)
		return root
	}
}

// unborn builds a checkout that holds no commit yet and stages the
// steps: `git diff --cached` then reads the index against the empty tree.
func unborn(steps ...step) func(t *testing.T) string {
	return func(t *testing.T) string {
		root := initRepo(t)
		writeQueue(t, root, "# Queue\n\n")
		stage(t, root, steps)
		return root
	}
}

// noCheckout is a directory without a .git, as a tree copied without
// its history or a nix build sandbox is.
func noCheckout(t *testing.T) string {
	t.Helper()
	root := t.TempDir()
	if _, err := rule.Toplevel(root); err == nil {
		t.Skip("the temporary directory lies in a git checkout")
	}
	writeQueue(t, root, "# Queue\n\n"+rows(" ", "Base row", 1, 10))
	return root
}

// initRepo makes an empty checkout below a fresh directory.
func initRepo(t *testing.T) string {
	t.Helper()
	if _, err := exec.LookPath("git"); err != nil {
		t.Skip("git is not installed")
	}
	root := t.TempDir()
	git(t, root, "-c", "init.defaultBranch=main", "init", "-q")
	return root
}

// stage runs the steps.
func stage(t *testing.T, root string, steps []step) {
	t.Helper()
	for _, s := range steps {
		s(t, root)
	}
}

// adds appends n rows from first on to the queue, ticked or open as
// state says, and stages the file, as the shell selftest's add_rows does.
func adds(n int, state string, first int) step {
	return func(t *testing.T, root string) {
		appendQueue(t, root, rows(state, "Staged row", first, n))
		git(t, root, "add", Queue)
	}
}

// removeHead deletes the first six lines of the queue: the title, the
// blank line and the first four open base rows, as `sed -i '1,6d'` does.
// Removed rows must not offset the three rows added after them.
func removeHead(t *testing.T, root string) {
	lines := strings.Split(readQueue(t, root), "\n")
	writeQueue(t, root, strings.Join(lines[6:], "\n"))
}

// rows writes n queue rows from first on.
func rows(state, label string, first, n int) string {
	var b strings.Builder
	for i := first; i < first+n; i++ {
		fmt.Fprintf(&b, "- [%s] [ready] **%s %d** — body → [docs/todo/pipeline.md](docs/todo/pipeline.md)\n",
			state, label, i)
	}
	return b.String()
}

func readQueue(t *testing.T, root string) string {
	t.Helper()
	out, err := os.ReadFile(filepath.Join(root, Queue))
	if err != nil {
		t.Fatal(err)
	}
	return string(out)
}

func writeQueue(t *testing.T, root, text string) {
	t.Helper()
	if err := os.WriteFile(filepath.Join(root, Queue), []byte(text), 0o644); err != nil {
		t.Fatal(err)
	}
}

func appendQueue(t *testing.T, root, text string) {
	t.Helper()
	f, err := os.OpenFile(filepath.Join(root, Queue), os.O_APPEND|os.O_WRONLY, 0o644)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := f.WriteString(text); err != nil {
		t.Fatal(err)
	}
	if err := f.Close(); err != nil {
		t.Fatal(err)
	}
}

// git runs git in dir, with the configuration of the user left out and
// an identity set, so that a commit needs no setup.
func git(t *testing.T, dir string, args ...string) {
	t.Helper()
	cmd := exec.Command("git", append([]string{"-C", dir}, args...)...)
	cmd.Env = append(os.Environ(),
		"GIT_CONFIG_GLOBAL=/dev/null", "GIT_CONFIG_NOSYSTEM=1",
		"GIT_AUTHOR_NAME=selftest", "GIT_AUTHOR_EMAIL=selftest@example.invalid",
		"GIT_COMMITTER_NAME=selftest", "GIT_COMMITTER_EMAIL=selftest@example.invalid")
	if out, err := cmd.CombinedOutput(); err != nil {
		t.Fatalf("git %s: %v\n%s", strings.Join(args, " "), err, out)
	}
}
