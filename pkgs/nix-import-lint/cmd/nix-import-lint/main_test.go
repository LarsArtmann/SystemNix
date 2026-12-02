package main

import (
	"encoding/json"
	"errors"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"

	"github.com/larsartmann/systemnix/nix-import-lint/internal/config"
	"github.com/larsartmann/systemnix/nix-import-lint/internal/finding"
)

const cleanConfig = `{"entrypoints": ["flake.nix"]}`

// repo writes files below a fresh directory and returns its path.
func repo(t *testing.T, files map[string]string) string {
	t.Helper()
	root := t.TempDir()
	for p, src := range files {
		full := filepath.Join(root, filepath.FromSlash(p))
		if err := os.MkdirAll(filepath.Dir(full), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(full, []byte(src), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	return root
}

// cli runs the command in dir and returns its exit code and output.
func cli(t *testing.T, dir string, args ...string) (int, string, string) {
	t.Helper()
	t.Chdir(dir)
	var out, errOut strings.Builder
	code := run(args, &out, &errOut)
	return code, out.String(), errOut.String()
}

func runIn(t *testing.T, files map[string]string, args ...string) (int, string, string) {
	t.Helper()
	if _, ok := files[config.FileName]; !ok {
		files[config.FileName] = cleanConfig
	}
	return cli(t, repo(t, files), args...)
}

var exitCodeCases = []struct {
		name  string
		files map[string]string
		args  []string
		code  int
		want  string // in stdout
		err   string // in stderr
	}{
		{"clean tree", map[string]string{"flake.nix": `{ imports = [ ./lib.nix ]; }`, "lib.nix": "{ }"}, nil,
			exitClean, "nix-import-lint OK: 0 finding(s) in 2 .nix files (2 used, 0 intentional orphans, 0 orphans)\n", ""},
		{"orphan", map[string]string{"flake.nix": `{ }`, "dead.nix": "{ }"}, nil,
			exitFindings, "dead.nix  [NIL001 orphan-file]", ""},
		{"dangling", map[string]string{"flake.nix": `{ x = import ./gone.nix; }`}, nil,
			exitFindings, "[NIL005 dangling-reference]", ""},
		{"no nix files under the root", map[string]string{config.FileName: `{"entrypoints": ["flake.nix"]}`, "README.md": "x"}, nil,
			exitError, "", "no .nix files under"},
		{"unknown configuration key", map[string]string{config.FileName: `{"entrypoint": ["flake.nix"]}`}, nil,
			exitError, "", `unknown field "entrypoint"`},
		{"entrypoint missing", map[string]string{"flake.nix": "{ }", config.FileName: `{"entrypoints": ["gone.nix"]}`}, []string{"-config", config.FileName},
			exitError, "", "entrypoint gone.nix is not a .nix file"},
		{"help", map[string]string{"flake.nix": "{ }"}, []string{"-h"},
			exitClean, "", "Usage of nix-import-lint:"},
		{"unknown format", map[string]string{"flake.nix": "{ }"}, []string{"-format", "yaml"},
			exitError, "", `unknown -format "yaml"`},
		{"unknown flag", map[string]string{"flake.nix": "{ }"}, []string{"-strict"},
			exitError, "", "flag provided but not defined"},
		{"unexpected argument", map[string]string{"flake.nix": "{ }"}, []string{"lib.nix"},
			exitError, "", `unexpected argument "lib.nix"`},
		{"version", map[string]string{"flake.nix": "{ }"}, []string{"-version"},
			exitClean, "nix-import-lint " + finding.Version + "\n", ""},
		{"explain a file outside the inventory", map[string]string{"flake.nix": "{ }"}, []string{"-explain", "README.md"},
			exitError, "", "README.md is not a .nix file"},
		{"staged without git", map[string]string{"flake.nix": "{ }"}, []string{"-staged"},
			exitError, "", "not a git checkout"},
		{"root without configuration", map[string]string{"flake.nix": "{ }", config.FileName: cleanConfig}, []string{"-root", "lib"},
			exitError, "", "no such file"},
}

func TestExitCodes(t *testing.T) {
	for _, tc := range exitCodeCases {
		t.Run(tc.name, func(t *testing.T) {
			code, out, errOut := runIn(t, tc.files, tc.args...)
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

func TestMissingConfigurationIsNoVerdict(t *testing.T) {
	root := repo(t, map[string]string{"flake.nix": "{ }"})
	code, _, errOut := cli(t, root)
	if code != exitError || !strings.Contains(errOut, "no "+config.FileName+" in the working directory or any ancestor") {
		t.Fatalf("without -root the configuration is searched upwards: code %d, stderr %q", code, errOut)
	}
	code, _, errOut = cli(t, root, "-root", root)
	if code != exitError || !strings.Contains(errOut, config.FileName+": no such file") {
		t.Fatalf("code %d, stderr %q", code, errOut)
	}
	code, _, errOut = runIn(t, map[string]string{"flake.nix": "{ }"}, "-root", "flake.nix")
	if code != exitError || !strings.Contains(errOut, "not a directory") {
		t.Fatalf("a file as root holds no repository: code %d, stderr %q", code, errOut)
	}
}

func TestJSONReport(t *testing.T) {
	code, out, _ := runIn(t, map[string]string{"flake.nix": `{ imports = [ ./a.nix ]; }`, "a.nix": "{ }", "b.nix": "{ }"}, "-format", "json")
	if code != exitFindings {
		t.Fatalf("exit code %d\n%s", code, out)
	}
	var report finding.Report
	if err := json.Unmarshal([]byte(out), &report); err != nil {
		t.Fatalf("not JSON: %v\n%s", err, out)
	}
	if report.Tool != "nix-import-lint" || report.Scope != finding.ScopeTree || report.OK || len(report.Findings) != 1 || report.Findings[0].Rule.ID != "NIL001" {
		t.Fatalf("report: %+v", report)
	}
}

func TestExplainFromASubdirectoryFindsTheRoot(t *testing.T) {
	root := repo(t, map[string]string{
		config.FileName:  cleanConfig,
		"flake.nix":      `{ imports = [ ./lib/a.nix ]; }`,
		"lib/a.nix":      `{ }`,
		"lib/b.nix":      `{ }`,
		"deep/dir/.keep": "",
	})
	code, out, errOut := cli(t, filepath.Join(root, "deep", "dir"), "-explain", "lib/a.nix")
	if code != exitClean || out != "lib/a.nix: used\n  used by flake.nix:1 (path)\n" {
		t.Fatalf("code %d, out %q, err %q", code, out, errOut)
	}
	code, out, _ = cli(t, root, "-explain", "lib/b.nix")
	if code != exitClean || !strings.HasPrefix(out, "lib/b.nix: UNUSED: nothing reaches it from an entrypoint\n") {
		t.Fatalf("code %d, out %q", code, out)
	}
}

func TestIntentionalRegister(t *testing.T) {
	const declared = `# nix-import-lint: intentional-orphan
# reason: kept as the reference setup for the proxy migration
# lift: the proxy migration is finished or abandoned for good
# since: 2026-11-01
`
	code, out, _ := runIn(t, map[string]string{"flake.nix": "{ }", "old.nix": declared + "{ }"}, "-list-intentional")
	want := "old.nix  since 2026-11-01\n  reason: kept as the reference setup for the proxy migration\n  lift: the proxy migration is finished or abandoned for good\n"
	if code != exitClean || out != want {
		t.Fatalf("code %d, out %q", code, out)
	}
	code, out, _ = runIn(t, map[string]string{"flake.nix": "{ }"}, "-list-intentional")
	if code != exitClean || out != "no intentional orphans\n" {
		t.Fatalf("code %d, out %q", code, out)
	}
}

func TestCensusOutput(t *testing.T) {
	code, out, _ := runIn(t, map[string]string{"flake.nix": `{ imports = [ ./a.nix ]; }`, "a.nix": "{ }", "b.nix": "{ }"}, "-census")
	want := "used   a.nix  <-  flake.nix:1 (path)\nUNUSED b.nix  <-  \nused   flake.nix  <-  \n"
	if code != exitClean || out != want {
		t.Fatalf("code %d, out %q", code, out)
	}
}

func TestStagedScopeFromTheCommandLine(t *testing.T) {
	if _, err := exec.LookPath("git"); err != nil {
		t.Skip("git is not installed")
	}
	root := repo(t, map[string]string{config.FileName: cleanConfig, "flake.nix": `{ imports = [ ./a.nix ]; }`, "a.nix": "{ }", "dead.nix": "{ }"})
	git(t, root, "init", "-q")
	git(t, root, "add", "-A")
	git(t, root, "commit", "-q", "-m", "base")
	if err := os.WriteFile(filepath.Join(root, "a.nix"), []byte("{ x = 1; }"), 0o644); err != nil {
		t.Fatal(err)
	}
	git(t, root, "add", "a.nix")

	code, out, _ := cli(t, root, "-staged")
	if code != exitClean || !strings.Contains(out, "already in the tree, not caused by this commit (1):\n  dead.nix  [NIL001 orphan-file]") ||
		!strings.HasSuffix(out, "nix-import-lint OK (staged): 0 finding(s) this commit must fix, 1 already in the tree\n") {
		t.Fatalf("code %d, out %q", code, out)
	}
	git(t, root, "rm", "-q", "--cached", "dead.nix")
	code, out, _ = cli(t, root, "-staged")
	if code != exitFindings || !strings.Contains(out, "dead.nix  [NIL006 untracked-file]") || !strings.Contains(out, "FAIL (staged): 2 finding(s) this commit must fix") {
		t.Fatalf("code %d, out %q", code, out)
	}
}

func TestAFailedWriteIsAnErrorExit(t *testing.T) {
	root := repo(t, map[string]string{config.FileName: cleanConfig, "flake.nix": "{ }"})
	t.Chdir(root)
	if code := run(nil, failing{errors.New("closed pipe")}, &strings.Builder{}); code != exitError {
		t.Fatalf("a report that could not be written exits %d, want %d", code, exitError)
	}
	if code := run(nil, &strings.Builder{}, failing{errors.New("closed pipe")}); code != exitClean {
		t.Fatalf("stderr is not written on a clean run, so its failure must not matter: exit %d", code)
	}
}

type failing struct{ err error }

func (f failing) Write([]byte) (int, error) { return 0, f.err }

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
