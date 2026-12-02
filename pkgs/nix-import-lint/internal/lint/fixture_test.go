package lint

import (
	"os"
	"os/exec"
	"path/filepath"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/larsartmann/systemnix/nix-import-lint/internal/config"
	"github.com/larsartmann/systemnix/nix-import-lint/internal/finding"
)

var now = time.Date(2026, 12, 1, 12, 0, 0, 0, time.UTC)

// declared is a complete, valid declaration.
const declared = `# nix-import-lint: intentional-orphan
# reason: kept as the reference setup for the proxy migration
# lift: the proxy migration is finished or abandoned for good
# since: 2026-11-01
`

// fixture is a repository on disk, with git when a case needs the index.
type fixture struct {
	t       *testing.T
	root    string
	withGit bool
}

func newFixture(t *testing.T, git bool, files map[string]string) *fixture {
	t.Helper()
	root := t.TempDir()
	for p, src := range files {
		mkdirAll(t, filepath.Dir(filepath.Join(root, filepath.FromSlash(p))))
		writeFile(t, filepath.Join(root, filepath.FromSlash(p)), src)
	}
	f := &fixture{t: t, root: root, withGit: git}
	if git {
		f.git("init", "-q")
		f.stage()
		f.git("commit", "-q", "-m", "base")
	}
	return f
}

func mkdirAll(t *testing.T, dir string) {
	t.Helper()
	if err := os.MkdirAll(dir, 0o755); err != nil {
		t.Fatal(err)
	}
}

func writeFile(t *testing.T, full, src string) {
	t.Helper()
	if err := os.WriteFile(full, []byte(src), 0o644); err != nil {
		t.Fatal(err)
	}
}

// git runs git in the fixture with a hermetic configuration.
func (f *fixture) git(args ...string) string {
	f.t.Helper()
	cmd := exec.Command("git", append([]string{"-C", f.root}, args...)...)
	cmd.Env = append(os.Environ(),
		"GIT_CONFIG_GLOBAL=/dev/null", "GIT_CONFIG_NOSYSTEM=1",
		"GIT_AUTHOR_NAME=t", "GIT_AUTHOR_EMAIL=t@example.invalid",
		"GIT_COMMITTER_NAME=t", "GIT_COMMITTER_EMAIL=t@example.invalid")
	out, err := cmd.CombinedOutput()
	if err != nil {
		f.t.Fatalf("git %s: %v\n%s", strings.Join(args, " "), err, out)
	}
	return string(out)
}

func (f *fixture) stage() { f.git("add", "-A") }

// write puts a file on disk without staging it.
func (f *fixture) write(p, src string) {
	mkdirAll(f.t, filepath.Dir(filepath.Join(f.root, filepath.FromSlash(p))))
	writeFile(f.t, filepath.Join(f.root, filepath.FromSlash(p)), src)
}

func (f *fixture) mkdir(p string) { mkdirAll(f.t, filepath.Join(f.root, filepath.FromSlash(p))) }

func (f *fixture) remove(p string) {
	if err := os.Remove(filepath.Join(f.root, filepath.FromSlash(p))); err != nil {
		f.t.Fatal(err)
	}
}

// run lints the fixture with the default entrypoint and one root alias.
func (f *fixture) run(staged bool, mutate ...func(*config.Config)) (*Result, error) {
	f.t.Helper()
	cfg := config.Config{Entrypoints: []string{"flake.nix"}, RootAliases: []string{"root"}}
	for _, m := range mutate {
		m(&cfg)
	}
	return Run(Options{Root: f.root, Config: cfg, ConfigName: config.FileName, Now: now, Staged: staged})
}

// check runs the fixture and returns the result or fails.
func (f *fixture) check(staged bool, mutate ...func(*config.Config)) *Result {
	f.t.Helper()
	res, err := f.run(staged, mutate...)
	if err != nil {
		f.t.Fatalf("Run: %v", err)
	}
	return res
}

// rules lists the findings as "NIL001 path" lines, in report order.
func rules(res *Result) []string {
	out := make([]string, 0, len(res.Report.Findings))
	for _, f := range res.Report.Findings {
		out = append(out, f.Rule.ID+" "+f.Path)
	}
	return out
}

func (f *fixture) wantRules(res *Result, want ...string) {
	f.t.Helper()
	if got := rules(res); !slices.Equal(got, want) {
		f.t.Fatalf("rules\n got %q\nwant %q", got, want)
	}
}

// finding returns the one finding with the rule ID, or fails.
func (f *fixture) finding(res *Result, id string) finding.Finding {
	f.t.Helper()
	var out []finding.Finding
	for _, x := range res.Report.Findings {
		if x.Rule.ID == id {
			out = append(out, x)
		}
	}
	if len(out) != 1 {
		f.t.Fatalf("want exactly one %s finding, got %d in %q", id, len(out), rules(res))
	}
	return out[0]
}

func evidenceOf(f finding.Finding) string { return strings.Join(f.Evidence, "\n") }

// byPath returns the one finding on path, or fails the test.
func byPath(res *Result, path string) finding.Finding {
	var out []finding.Finding
	for _, x := range res.Report.Findings {
		if x.Path == path {
			out = append(out, x)
		}
	}
	if len(out) != 1 {
		panic("want exactly one finding on " + path + ", got " + strings.Join(rules(res), ", "))
	}
	return out[0]
}
