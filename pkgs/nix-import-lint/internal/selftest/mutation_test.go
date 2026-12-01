// Package selftest holds the checks the test suite runs on itself: that
// every mutant of the linter is killed, and that the module keeps the house
// rules (file and function length, no `any`, ASCII sources).
package selftest

// Discrimination proof for the whole module.
//
// Every mutant below breaks one rule of the linter on purpose, and the
// suite must fail for each: a mutant that passes means the suite does not
// test what it claims. Mutants are applied to a copy of the module in a
// temporary directory, never to the working tree, and a mutant that does
// not compile is reported as a broken mutant rather than counted as killed.
//
//	go test ./internal/selftest                         # every mutant
//	go test ./internal/selftest -run TestMutants/orphan # one rule family

import (
	"io/fs"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
)

// mutationChild is set in the environment of the suite that runs inside a
// mutated copy, where this proof must not start again.
const mutationChild = "NIX_IMPORT_LINT_MUTATION_CHILD"

// moduleRoot is the directory that holds go.mod.
var moduleRoot = findModuleRoot()

// findModuleRoot walks up from the working directory of the test binary to
// the directory that holds go.mod; "" when there is none.
func findModuleRoot() string {
	for dir, err := os.Getwd(); err == nil && dir != ""; dir = filepath.Dir(dir) {
		if _, err := os.Stat(filepath.Join(dir, "go.mod")); err == nil {
			return dir
		}
	}
	return ""
}

type mutant struct {
	name string
	file string
	from string // must occur exactly once in the file
	to   string
}

const lintDir = "internal/lint/"

var mutants = []mutant{
	{"orphans-never-reported", lintDir + "judge.go",
		"if !used && len(a.decls[f.Path]) == 0 {", "if false && !used && len(a.decls[f.Path]) == 0 {"},
	{"dynamic-import-needs-no-filename", lintDir + "wire.go",
		"\t\tfor name := range a.names {\n",
		"\t\tfor _, f := range a.inv.Files {\n\t\t\tname := path.Base(f.Path)\n\t\t\tif path.Dir(f.Path) != dirRef {\n\t\t\t\tcontinue\n\t\t\t}\n"},
	{"anchored-missing-reference-ignored", "internal/refs/paths.go",
		"\tif anchored && len(refs) == 0 {", "\tif false && anchored && len(refs) == 0 {"},
	{"declaration-expiry-ignored", "internal/declaration/declaration.go",
		"err == nil && now.After(day.AddDate(0, 0, 1)) {", "err == nil && false && now.After(day.AddDate(0, 0, 1)) {"},
	{"removal-does-not-widen-staged-judgment", lintDir + "judge.go",
		"removes := len(commit.Removed) > 0", "removes := false"},
	{"discovery-exclusions-ignored", lintDir + "wire.go",
		"if excluded, _ := glob.MatchAny(rule.Exclude, name); !excluded {",
		"if excluded, _ := glob.MatchAny(rule.Exclude, name); !excluded || name != \"\" {"},
	{"script-mentions-are-not-roots", lintDir + "wire.go",
		"\t\t\ta.scriptRoots = append(a.scriptRoots, target)\n", ""},
	{"directory-import-reaches-whole-directory", lintDir + "wire.go",
		"\t\tif target := r.To + \"/default.nix\"; a.inv.IsNix(target) {\n\t\t\ta.graph.Add(file, target, r.Pos, \"directory import of \"+r.To)\n\t\t}",
		"\t\tfor _, f := range a.inv.Files {\n\t\t\tif strings.HasPrefix(f.Path, r.To+\"/\") {\n\t\t\t\ta.graph.Add(file, f.Path, r.Pos, \"directory import of \"+r.To)\n\t\t\t}\n\t\t}"},
	{"error-exits-clean", "cmd/nix-import-lint/main.go",
		"\t_, _ = io.WriteString(w, text)\n\treturn exitError", "\t_, _ = io.WriteString(w, text)\n\treturn exitClean"},
	{"result-without-analysis", lintDir + "lint.go",
		"return &Result{Report: a.report(), a: a}, nil", "return &Result{Report: a.report()}, nil"},
	{"untracked-file-not-reported", lintDir + "judge.go",
		"\t\tif f.Untracked {", "\t\tif false && f.Untracked {"},
	{"stale-declaration-accepted", lintDir + "judge.go",
		"\tcase used:\n\t\ta.findings = append(a.findings, finding.New(finding.DeclarationStale",
		"\tcase false:\n\t\ta.findings = append(a.findings, finding.New(finding.DeclarationStale"},
	{"discovery-rule-not-cross-checked", lintDir + "wire.go",
		"\t\tproblems = append(problems, a.discoveryEvidence(rule)...)\n", ""},
	{"path-in-a-comment-is-a-reference", "internal/nixlex/scan.go",
		"\tcase c == '#':\n\t\tl.lineComment()", "\tcase c == '#':\n\t\tl.advance()"},
	{"invalid-declaration-accepted", lintDir + "judge.go",
		"\tcase d.Status() == declaration.Invalid:", "\tcase d.Status() == declaration.Invalid && false:"},
	{"untracked-reference-does-not-block", lintDir + "judge.go",
		"(f.Rule == finding.UntrackedFile && a.referencedByChanged(f.Path, commit))", "false"},
}

func TestMutants(t *testing.T) {
	if os.Getenv(mutationChild) != "" {
		t.Skip("the suite inside a mutated copy does not run the proof again")
	}
	if testing.Short() {
		t.Skip("the proof takes about fifteen seconds: skipped in short mode")
	}
	if _, err := exec.LookPath("go"); err != nil {
		t.Skip("go is not on PATH")
	}
	root := copyModule(t)
	t.Run("unmutated-copy-passes", func(t *testing.T) {
		if out, err := suite(root); err != nil {
			t.Fatalf("the copy must pass its own suite before any mutant is applied:\n%s", out)
		}
	})
	for _, m := range mutants {
		t.Run(m.name, func(t *testing.T) { kill(t, root, m) })
	}
}

// kill applies one mutant to the copy of the module, requires the suite of
// the copy to fail, and restores the file for the next mutant.
func kill(t *testing.T, root string, m mutant) {
	t.Helper()
	file := filepath.Join(root, filepath.FromSlash(m.file))
	original, err := os.ReadFile(file)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		if err := os.WriteFile(file, original, 0o644); err != nil {
			t.Errorf("restoring %s for the next mutant: %v", m.file, err)
		}
	})
	if n := strings.Count(string(original), m.from); n != 1 {
		t.Fatalf("anchor found %d times in %s: update the mutant", n, m.file)
	}
	broken := strings.Replace(string(original), m.from, m.to, 1)
	if err := os.WriteFile(file, []byte(broken), 0o644); err != nil {
		t.Fatal(err)
	}
	out, err := suite(root)
	if err == nil {
		t.Fatalf("SURVIVED: the suite passes with this rule broken, so no test covers it")
	}
	if !strings.Contains(out, "--- FAIL") {
		t.Fatalf("the mutant does not compile or crashes the suite; repair the mutant:\n%s", out)
	}
	t.Logf("killed by %s", failingTests(out))
}

// suite runs the test suite of the copy, without this package's self-checks,
// and returns its output. The packages are listed and named explicitly:
// the module root holds no package of its own.
func suite(root string) (string, error) {
	pkgs, err := output(exec.Command("go", "list", "./..."), root)
	if err != nil {
		return pkgs, err
	}
	tested := []string{"test", "-count=1", "-short"}
	for _, pkg := range strings.Fields(pkgs) {
		if !strings.HasSuffix(pkg, "/internal/selftest") {
			tested = append(tested, pkg)
		}
	}
	return output(exec.Command("go", tested...), root)
}

// output runs cmd below root with the child marker set and returns what it
// printed, together with its exit status.
func output(cmd *exec.Cmd, root string) (string, error) {
	cmd.Dir = root
	cmd.Env = append(os.Environ(), mutationChild+"=1")
	out, err := cmd.CombinedOutput()
	return string(out), err
}

// copyModule copies the module below a fresh temporary directory.
func copyModule(t *testing.T) string {
	t.Helper()
	dst := filepath.Join(t.TempDir(), "module")
	copyOne := func(path string, d fs.DirEntry, err error) error {
		switch {
		case err != nil:
			return err
		case d.IsDir() && d.Name() == ".git":
			return fs.SkipDir
		case d.IsDir():
			return os.MkdirAll(filepath.Join(dst, rel(path)), 0o755)
		}
		return copyFile(path, filepath.Join(dst, rel(path)), d)
	}
	if err := filepath.WalkDir(moduleRoot, copyOne); err != nil {
		t.Fatal(err)
	}
	return dst
}

// rel is path below the module root, in the host separator's form.
func rel(path string) string {
	rest, err := filepath.Rel(moduleRoot, path)
	if err != nil {
		return filepath.Base(path)
	}
	return rest
}

// copyFile copies one regular file; anything else (a symlink, a socket, a
// built binary's test output) is left out.
func copyFile(src, dst string, d fs.DirEntry) error {
	if !d.Type().IsRegular() {
		return nil
	}
	data, err := os.ReadFile(src)
	if err != nil {
		return err
	}
	info, err := d.Info()
	if err != nil {
		return err
	}
	return os.WriteFile(dst, data, info.Mode().Perm())
}

// failingTests lists the tests a run failed, one per line of output.
func failingTests(out string) string {
	var names []string
	for _, line := range strings.Split(out, "\n") {
		if strings.HasPrefix(line, "--- FAIL") {
			names = append(names, strings.Fields(line)[2])
		}
	}
	if len(names) == 0 {
		return "no --- FAIL line"
	}
	return strings.Join(names, ", ")
}
