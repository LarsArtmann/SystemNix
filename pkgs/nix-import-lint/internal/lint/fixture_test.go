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

func TestCleanTreePasses(t *testing.T) {
	t.Parallel()
	f := newFixture(t, false, map[string]string{
		"flake.nix": `{ imports = [ ./lib.nix ]; }`,
		"lib.nix":   `{ x = 1; }`,
	})
	res := f.check(false)
	if !res.Report.OK || len(res.Report.Findings) != 0 {
		t.Fatalf("want a clean report, got %q", rules(res))
	}
	if res.Report.Scope != finding.ScopeTree || res.Report.Tool != "nix-import-lint" || res.Report.Version != finding.Version {
		t.Fatalf("report header: %+v", res.Report)
	}
	want := finding.Summary{Files: 2, Used: 2}
	if res.Report.Summary != want {
		t.Fatalf("summary: got %+v, want %+v", res.Report.Summary, want)
	}
}

func TestOrphansAndTheirEvidence(t *testing.T) {
	t.Parallel()
	f := newFixture(t, false, map[string]string{
		"flake.nix": `{ imports = [ ./a.nix ]; }`,
		"a.nix":     `{ imports = [ ./b.nix ]; }`,
		"b.nix":     `{ }`,
		"c.nix":     `{ }`,
		"d.nix":     `{ }`,
		"e.nix":     `{ imports = [ ./d.nix ]; }`,
	})
	res := f.check(false)
	f.wantRules(res, "NIL001 c.nix", "NIL001 d.nix", "NIL001 e.nix")
	if got := evidenceOf(byPath(res, "c.nix")); len(got) > 0 {
		t.Fatalf("c.nix has no importer, want no evidence, got %q", got)
	}
	orphan := byPath(res, "d.nix")
	want := "imported only by e.nix:1 (path), which is itself unused"
	if got := evidenceOf(orphan); !strings.Contains(got, want) {
		t.Fatalf("d.nix evidence: got %q, want it to contain %q", got, want)
	}
	if !strings.Contains(orphan.Fix, "# nix-import-lint: intentional-orphan\n") || !strings.Contains(orphan.Fix, "# since: 2026-12-01") {
		t.Fatalf("fix must carry the declaration stub with today's date, got %q", orphan.Fix)
	}
	s := res.Report.Summary
	if s.Used != 3 || s.Orphans != 3 || s.IntentionalOrphans != 0 {
		t.Fatalf("summary: got %+v", s)
	}
}

func TestOrphanCarriesTheConfiguredHint(t *testing.T) {
	t.Parallel()
	f := newFixture(t, false, map[string]string{
		"flake.nix":        `{ }`,
		"tests/test-x.nix": `{ }`,
		"pkgs/tool.nix":    `{ }`,
	})
	res := f.check(false, func(c *config.Config) {
		c.FixHints = []config.FixHint{{Glob: "tests/test-*.nix", Hint: "register it in tests/default.nix"}}
	})
	if got := byPath(res, "tests/test-x.nix").Fix; !strings.HasPrefix(got, "register it in tests/default.nix, or declare it intentional:\n") {
		t.Fatalf("tests/test.nix fix: %q", got)
	}
	if got := byPath(res, "pkgs/tool.nix").Fix; !strings.HasPrefix(got, "import it from the file that needs it, delete it, or declare it intentional:\n") {
		t.Fatalf("a path without a hint gets the generic fix, got %q", got)
	}
}

func TestDocumentedOrphanIsListedNotReported(t *testing.T) {
	t.Parallel()
	f := newFixture(t, false, map[string]string{
		"flake.nix":   `{ }`,
		"orphan.nix":  declared + `{ }`,
		"orphan2.nix": strings.Replace(declared, "# since: 2026-11-01\n", "# since: 2026-11-01\n# until: 2027-01-15\n", 1) + `{ }`,
	})
	res := f.check(false)
	f.wantRules(res)
	want := []finding.IntentionalOrphan{
		{Path: "orphan.nix", Since: "2026-11-01", Reason: "kept as the reference setup for the proxy migration", Lift: "the proxy migration is finished or abandoned for good"},
		{Path: "orphan2.nix", Since: "2026-11-01", Until: "2027-01-15", Reason: "kept as the reference setup for the proxy migration", Lift: "the proxy migration is finished or abandoned for good"},
	}
	if !slices.Equal(res.Report.Intentional, want) {
		t.Fatalf("intentional orphans:\n got %+v\nwant %+v", res.Report.Intentional, want)
	}
	if res.Report.Summary.IntentionalOrphans != 2 || res.Report.Summary.Orphans != 0 {
		t.Fatalf("summary: %+v", res.Report.Summary)
	}
	if res.Used("orphan.nix") {
		t.Fatal("a documented orphan is still unused")
	}
}

func TestDeclarationOnAUsedFileIsStale(t *testing.T) {
	t.Parallel()
	f := newFixture(t, false, map[string]string{
		"flake.nix":  `{ imports = [ ./x.nix ./shorty.nix ]; }`,
		"x.nix":      declared + `{ }`,
		"shorty.nix": strings.Replace(declared, "kept as the reference setup for the proxy migration", "reference", 1) + `{ }`,
	})
	res := f.check(false)
	f.wantRules(res, "NIL002 shorty.nix", "NIL002 x.nix")
	x := byPath(res, "x.nix")
	if x.Line != 1 || !strings.Contains(x.Message, "something uses it") || x.Fix != "delete the declaration" {
		t.Fatalf("stale declaration finding: %+v", x)
	}
	if got := evidenceOf(x); !strings.Contains(got, "used by flake.nix:1 (path)") {
		t.Fatalf("evidence names the user: %q", got)
	}
}

func TestInvalidDeclarations(t *testing.T) {
	t.Parallel()
	valid := func(fields string) string {
		return "# nix-import-lint: intentional-orphan\n" + fields
	}
	cases := []struct {
		name   string
		header string
		want   []string
	}{
		{"short reason", valid("# reason: reference only\n# lift: the migration ends or is abandoned\n# since: 2026-11-01\n"), []string{`field "reason" is too short (14 characters, at least 20)`}},
		{"placeholder reason", valid("# reason: TODO\n# lift: the migration ends or is abandoned\n# since: 2026-11-01\n"), []string{`field "reason" is a placeholder`}},
		{"missing lift", valid("# reason: kept as the reference setup for the migration\n# since: 2026-11-01\n"), []string{`field "lift" is missing`}},
		{"short lift", valid("# reason: kept as the reference setup for the migration\n# lift: deleted\n# since: 2026-11-01\n"), []string{`field "lift" is too short`}},
		{"missing since", valid("# reason: kept as the reference setup for the migration\n# lift: the migration ends or is abandoned\n"), []string{`field "since" is missing`}},
		{"future since", valid("# reason: kept as the reference setup for the migration\n# lift: the migration ends or is abandoned\n# since: 2027-01-01\n"), []string{`field "since" is 2027-01-01, which is in the future`}},
		{"bad until", valid("# reason: kept as the reference setup for the migration\n# lift: the migration ends or is abandoned\n# since: 2026-11-01\n# until: soon\n"), []string{`field "until" is "soon", expected 2006-01-02`}},
		{"unknown field", valid("# reason: kept as the reference setup for the migration\n# lift: the migration ends or is abandoned\n# since: 2026-11-01\n# becAUSE: no\n"), []string{`unknown field "because"`}},
		{"field given twice", valid("# reason: kept as the reference setup for the migration\n# lift: the migration ends or is abandoned\n# since: 2026-11-01\n# since: 2026-11-02\n"), []string{`field "since" is given twice`}},
		{"unknown directive", "# nix-import-lint: ignore\n", []string{`unknown directive "ignore"`}},
		{"misspelled directive", "# nix-import-lint: intentional-orphen\n", []string{`unknown directive "intentional-orphen"`}},
		{"dashed tool name", "# nix import lint: intentional-orphan\n", []string{"malformed directive"}},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			f := newFixture(t, false, map[string]string{"flake.nix": `{ }`, "x.nix": tc.header + `{ }`})
			res := f.check(false)
			f.wantRules(res, "NIL003 x.nix")
			got := evidenceOf(f.finding(res, "NIL003"))
			for _, w := range tc.want {
				if !strings.Contains(got, w) {
					t.Fatalf("evidence %q does not contain %q", got, w)
				}
			}
			if res.Report.Summary.Orphans != 1 || res.Report.Summary.IntentionalOrphans != 0 {
				t.Fatalf("an invalid declaration leaves the file an orphan: %+v", res.Report.Summary)
			}
		})
	}
}

func TestSecondDeclarationIsReportedAndTheFirstStillJudged(t *testing.T) {
	t.Parallel()
	f := newFixture(t, false, map[string]string{
		"flake.nix": `{ imports = [ ./used.nix ]; }`,
		"used.nix":  declared + `# reason: a second block\n` + "{ }",
		"dead.nix": declared + `# nix-import-lint: intentional-orphan
# reason: kept as the reference setup for the migration
# lift: the migration ends or is abandoned
# since: 2026-11-01
` + "{ }",
	})
	res := f.check(false)
	f.wantRules(res, "NIL003 dead.nix", "NIL002 used.nix")
	if res.Report.Summary.IntentionalOrphans != 1 {
		t.Fatalf("the first declaration of dead.nix still counts: %+v", res.Report.Summary)
	}
}

func TestExpiredDeclaration(t *testing.T) {
	t.Parallel()
	cases := []struct {
		until string
		want  []string
	}{
		{"2026-11-30", []string{"NIL004 x.nix"}},
		{"2026-12-01", nil},
		{"2026-12-02", nil},
	}
	for _, tc := range cases {
		t.Run("until "+tc.until, func(t *testing.T) {
			src := strings.Replace(declared, "# since: 2026-11-01\n", "# since: 2026-11-01\n# until: "+tc.until+"\n", 1) + `{ }`
			f := newFixture(t, false, map[string]string{"flake.nix": `{ }`, "x.nix": src})
			res := f.check(false)
			f.wantRules(res, tc.want...)
			if len(tc.want) > 0 {
				f := f.finding(res, "NIL004")
				if !strings.Contains(f.Message, "ran past its until date "+tc.until) || res.Report.Summary.Orphans != 1 {
					t.Fatalf("expired finding: %+v, summary %+v", f, res.Report.Summary)
				}
			}
		})
	}
}

func TestProseThatMentionsTheToolIsNotADeclaration(t *testing.T) {
	t.Parallel()
	f := newFixture(t, false, map[string]string{
		"flake.nix": `{ }`,
		"x.nix":     "# This file is checked by nix-import-lint and documented in the README.\n{ }",
	})
	f.wantRules(f.check(false), "NIL001 x.nix")
}

func TestDanglingReferences(t *testing.T) {
	t.Parallel()
	cases := []struct {
		name string
		src  string
		want []string
	}{
		{"path literal", `{ x = import ./gone.nix; }`, []string{"NIL005 flake.nix"}},
		{"root string", `{ x = root + "/gone.nix"; }`, []string{"NIL005 flake.nix"}},
		{"interpolated root", `{ x = "${root}/gone.nix"; }`, []string{"NIL005 flake.nix"}},
		{"absolute path literal", `{ x = /etc/gone.nix; }`, nil},
		{"unanchored string", `{ x = "/etc/gone.nix"; }`, nil},
		{"string with spaces", `{ x = "see gone.nix for details"; }`, nil},
		{"in a comment", "# import ./gone.nix\n{ }", nil},
		{"in an indented string", "{ x = ''\n  import ./gone.nix\n''; }", nil},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			f := newFixture(t, false, map[string]string{"flake.nix": tc.src})
			res := f.check(false)
			f.wantRules(res, tc.want...)
			if len(tc.want) > 0 {
				if f := f.finding(res, "NIL005"); f.Line != 1 || !strings.Contains(f.Message, "gone.nix, which does not exist") {
					t.Fatalf("dangling finding: %+v", f)
				}
			}
		})
	}
}

func TestWhatCountsAsAUse(t *testing.T) {
	t.Parallel()
	cases := []struct {
		name string
		src  string
	}{
		{"comment mention", "# import ./x.nix\n{ }"},
		{"string prose mention", `{ doc = "see x.nix"; }`},
		{"bare root path", `{ src = ./.; }`},
		{"root without a path", `{ r = root; }`},
	}
	for _, tc := range cases {
		t.Run(tc.name+" does not use x.nix", func(t *testing.T) {
			f := newFixture(t, false, map[string]string{"flake.nix": tc.src, "x.nix": "{ }"})
			f.wantRules(f.check(false), "NIL001 x.nix")
		})
	}
	uses := []struct {
		name string
		src  string
	}{
		{"path literal", `{ x = import ./x.nix; }`},
		{"directory import", `{ x = import ./lib; }`},
		{"root string", `{ x = root + "/x.nix"; }`},
		{"interpolated root", `{ x = "${root}/x.nix"; }`},
		{"bound directory", `{ d = root + "/lib"; x = "${d}/x.nix"; }`},
		{"dynamic import with a name", `{ n = "x.nix"; d = import ./${n}; }`},
	}
	for _, tc := range uses {
		t.Run(tc.name+" uses x.nix", func(t *testing.T) {
			f := newFixture(t, false, map[string]string{"flake.nix": tc.src, "x.nix": "{ }"})
			f.mkdir("lib")
			if tc.name == "directory import" || tc.name == "bound directory" {
				f.write("lib/x.nix", "{ }")
				f.remove("x.nix")
			}
			if tc.name == "directory import" {
				f.write("lib/default.nix", "{ imports = [ ./x.nix ]; }")
			}
			f.wantRules(f.check(false))
		})
	}
}

func TestDirectoryImportReachesOnlyDefaultNix(t *testing.T) {
	t.Parallel()
	f := newFixture(t, false, map[string]string{
		"flake.nix":       `{ x = import ./lib; }`,
		"lib/default.nix": `{ }`,
		"lib/other.nix":   `{ }`,
	})
	f.wantRules(f.check(false), "NIL001 lib/other.nix")
}

func TestDynamicImportNeedsTheFilename(t *testing.T) {
	t.Parallel()
	f := newFixture(t, false, map[string]string{
		"flake.nix":     `{ n = "c.nix"; d = import ./modules/${n}; }`,
		"modules/a.nix": "{ }",
		"modules/b.nix": "{ }",
		"modules/c.nix": "{ }",
	})
	res := f.check(false)
	f.wantRules(res, "NIL001 modules/a.nix", "NIL001 modules/b.nix")
	got := evidenceOf(byPath(res, "modules/a.nix"))
	if !strings.Contains(got, `flake.nix:1 imports a file of modules dynamically (./modules/)`) {
		t.Fatalf("orphan evidence explains the dynamic import: %q", got)
	}
	if !res.Used("modules/c.nix") {
		t.Fatal("c.nix is used: its name appears as a string literal")
	}
}

func TestDynamicPathInItsFirstSegment(t *testing.T) {
	t.Parallel()
	f := newFixture(t, false, map[string]string{
		"flake.nix": `{ n = "x.nix"; d = import ./${n}; }`,
		"x.nix":     "{ }",
		"y.nix":     "{ }",
	})
	res := f.check(false)
	f.wantRules(res, "NIL001 y.nix")
	if !res.Used("x.nix") {
		t.Fatal("./${n} is a dynamic import of the current directory")
	}
}

func TestScriptMentionIsARootAndDocsNeverCount(t *testing.T) {
	t.Parallel()
	f := newFixture(t, false, map[string]string{
		"flake.nix":    `{ }`,
		"a.nix":        `{ imports = [ ./a-child.nix ]; }`,
		"a-child.nix":  `{ }`,
		"b.nix":        `{ }`,
		"scripts/x.sh": "#!/bin/sh\nnix-instantiate --parse \"$root/a.nix\"\n",
		"README.md":    "The file b.nix is documented here.",
	})
	res := f.check(false, func(c *config.Config) { c.ScriptGlobs = []string{"scripts/*.sh"} })
	f.wantRules(res, "NIL001 b.nix")
	if res.Report.Summary.ScriptReferences != 1 || res.Report.Summary.Used != 3 {
		t.Fatalf("a.nix and what it imports are used through the script: %+v", res.Report.Summary)
	}
}

func TestEnumerationIsNotAnImport(t *testing.T) {
	t.Parallel()
	f := newFixture(t, false, map[string]string{
		"flake.nix":     `{ l = builtins.readDir ./modules; }`,
		"modules/a.nix": "{ }",
	})
	res := f.check(false)
	f.wantRules(res, "NIL001 modules/a.nix")
	if got := evidenceOf(byPath(res, "modules/a.nix")); !strings.Contains(got, "flake.nix:1 enumerates modules at run time (readDir)") {
		t.Fatalf("orphan evidence names the enumeration: %q", got)
	}
}

func TestDiscoveryRule(t *testing.T) {
	t.Parallel()
	files := map[string]string{
		"flake.nix": `{ lib, ... }:
let files = lib.filterAttrs (n: v: v == "regular" && lib.hasSuffix ".nix" n && !(lib.hasPrefix "_" n)) (builtins.readDir ./modules);
in { imports = map (f: ./modules/${f}) (lib.attrNames files); }
`,
		"modules/a.nix":       "{ }",
		"modules/b.nix":       "{ }",
		"modules/_x.nix":      "{ }",
		"modules/sub/c.nix":   "{ }",
		"flake/parts/one.nix": "{ }",
	}
	rule := func(dir, declaredIn string, exclude ...string) func(*config.Config) {
		return func(c *config.Config) {
			c.Discovery = []config.Discovery{{Dir: dir, DeclaredIn: declaredIn, Exclude: exclude}}
			c.FixHints = []config.FixHint{{Glob: "modules/nixos/*/_*.nix", Hint: "import it from the module that owns it"}, {Glob: "modules/_*.nix", Hint: "import it from the module that owns it"}}
		}
	}
	res := newFixture(t, false, files).check(false, rule("modules", "flake.nix", "_*.nix"))
	f := &fixture{t: t}
	f.wantRules(res, "NIL001 flake/parts/one.nix", "NIL001 modules/_x.nix", "NIL001 modules/sub/c.nix")
	if !res.Used("modules/a.nix") || res.Used("modules/sub/c.nix") || res.Report.Summary.Discovered != 2 {
		t.Fatalf("the rule covers a.nix and b.nix only: %+v", res.Report.Summary)
	}
	if got := byPath(res, "modules/_x.nix").Fix; !strings.HasPrefix(got, "import it from the module that owns it, or declare it") {
		t.Fatalf("an excluded file gets its hint: %q", got)
	}
}

func TestDiscoveryRuleWithoutExclusion(t *testing.T) {
	t.Parallel()
	f := newFixture(t, false, map[string]string{
		"flake.nix":      `{ lib }: { imports = map (f: ./modules/${f}) (lib.attrNames (builtins.readDir ./modules)); }`,
		"modules/a.nix":  "{ }",
		"modules/_x.nix": "{ }",
	})
	res := f.check(false, func(c *config.Config) {
		c.Discovery = []config.Discovery{{Dir: "modules", DeclaredIn: "flake.nix"}}
	})
	f.wantRules(res)
	if !res.Used("modules/_x.nix") {
		t.Fatal("without exclusions every file of the directory is covered")
	}
}

func TestStaleDiscoveryRules(t *testing.T) {
	t.Parallel()
	const names = `{ d = ./modules; l = builtins.readDir ./modules; }`
	cases := []struct {
		name  string
		files map[string]string
		rule  config.Discovery
		want  []string
	}{
		{"directory gone",
			map[string]string{"flake.nix": names},
			config.Discovery{Dir: "modules/zzz", DeclaredIn: "flake.nix"},
			[]string{"directory modules/zzz does not exist", "flake.nix never names modules/zzz as a path", "the rule imports no file"}},
		{"declaring file gone",
			map[string]string{"flake.nix": names, "modules/a.nix": "{ }"},
			config.Discovery{Dir: "modules", DeclaredIn: "gone.nix"},
			[]string{"gone.nix is not a .nix file of this repository"}},
		{"no enumeration left",
			map[string]string{"flake.nix": `{ d = ./modules; }`, "modules/a.nix": "{ }"},
			config.Discovery{Dir: "modules", DeclaredIn: "flake.nix"},
			[]string{"flake.nix calls neither readDir nor listFilesRecursive"}},
		{"directory no longer named",
			map[string]string{"flake.nix": `{ l = builtins.readDir d; }`, "modules/a.nix": "{ }"},
			config.Discovery{Dir: "modules", DeclaredIn: "flake.nix"},
			[]string{"flake.nix never names modules as a path"}},
		{"exclusion without evidence",
			map[string]string{"flake.nix": names, "modules/a.nix": "{ }"},
			config.Discovery{Dir: "modules", DeclaredIn: "flake.nix", Exclude: []string{"x_*.nix"}},
			[]string{`exclusion "x_*.nix" has no evidence: no string literal "x_" in flake.nix`}},
		{"empty directory",
			map[string]string{"flake.nix": names},
			config.Discovery{Dir: "modules", DeclaredIn: "flake.nix"},
			[]string{"the rule imports no file"}},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			f := newFixture(t, false, tc.files)
			if tc.name == "empty directory" {
				f.mkdir("modules")
				f.write("modules/notes.txt", "not a module")
			}
			res := f.check(false, func(c *config.Config) { c.Discovery = []config.Discovery{tc.rule} })
			var got []finding.Finding
			for _, x := range res.Report.Findings {
				if x.Rule.ID == "NIL007" {
					got = append(got, x)
				}
			}
			if len(got) != len(tc.want) {
				t.Fatalf("want %d discovery findings, got %+v", len(tc.want), rules(res))
			}
			for i, w := range tc.want {
				if got[i].Path != config.FileName || !strings.Contains(got[i].Message, w) || got[i].Fix != "update or remove the rule so it matches the code" {
					t.Fatalf("finding %d: %+v, want it to say %q", i, got[i], w)
				}
			}
		})
	}
}

func TestExcludeRemovesFilesFromTheInventory(t *testing.T) {
	t.Parallel()
	f := newFixture(t, false, map[string]string{
		"flake.nix":        `{ }`,
		"tests/a.nix":      `{ }`,
		"tests/deep/b.nix": `{ }`,
		"c.nix":            `{ }`,
	})
	res := f.check(false, func(c *config.Config) { c.Exclude = []string{"tests/**"} })
	f.wantRules(res, "NIL001 c.nix")
	if res.Report.Summary.Files != 2 {
		t.Fatalf("excluded files are not counted: %+v", res.Report.Summary)
	}
}

func TestUntrackedFile(t *testing.T) {
	t.Parallel()
	if _, err := exec.LookPath("git"); err != nil {
		t.Skip("git is not installed")
	}
	f := newFixture(t, true, map[string]string{"flake.nix": `{ imports = [ ./a.nix ]; }`, "a.nix": "{ }"})
	f.wantRules(f.check(false))
	f.write("b.nix", "{ }")
	res := f.check(false)
	f.wantRules(res, "NIL001 b.nix", "NIL006 b.nix")
	if got := f.finding(res, "NIL006").Fix; !strings.HasPrefix(got, "git add the file") {
		t.Fatalf("fix: %q", got)
	}
	f.stage()
	f.wantRules(f.check(false), "NIL001 b.nix")
}

func TestWithoutGitNothingIsUntracked(t *testing.T) {
	t.Parallel()
	f := newFixture(t, false, map[string]string{"flake.nix": `{ }`, "a.nix": "{ }"})
	res := f.check(false)
	f.wantRules(res, "NIL001 a.nix")
	for _, x := range res.Report.Findings {
		if x.Rule.ID == "NIL006" {
			t.Fatal("a tree without git cannot have an untracked file")
		}
	}
}

func TestRunFailsClosed(t *testing.T) {
	t.Parallel()
	t.Run("missing entrypoint", func(t *testing.T) {
		f := newFixture(t, false, map[string]string{"flake.nix": `{ }`, "nope.nix": "{ }"})
		f.remove("nope.nix")
		_, err := f.run(false, func(c *config.Config) { c.Entrypoints = []string{"flake.nix", "nope.nix"} })
		if err == nil || !strings.Contains(err.Error(), "entrypoint nope.nix is not a .nix file") {
			t.Fatalf("want an entrypoint error, got %v", err)
		}
	})
	t.Run("no .nix files", func(t *testing.T) {
		f := newFixture(t, false, map[string]string{"README.md": "no nix here"})
		_, err := f.run(false, func(c *config.Config) { c.Entrypoints = nil })
		if err == nil || !strings.Contains(err.Error(), "no .nix files under") {
			t.Fatalf("want an empty-tree error, got %v", err)
		}
	})
	t.Run("unlexable file", func(t *testing.T) {
		f := newFixture(t, false, map[string]string{"flake.nix": `{ }`, "broken.nix": "{ x = \"never closed;\n"})
		_, err := f.run(false)
		if err == nil || !strings.Contains(err.Error(), "broken.nix:1:") || !strings.Contains(err.Error(), "no verdict is possible") {
			t.Fatalf("want a lex error naming the file, got %v", err)
		}
	})
	t.Run("invalid configuration", func(t *testing.T) {
		f := newFixture(t, false, map[string]string{"flake.nix": `{ }`})
		_, err := f.run(false, func(c *config.Config) { c.Exclude = []string{"[unclosed"} })
		if err == nil || !strings.Contains(err.Error(), "invalid configuration") {
			t.Fatalf("want a configuration error, got %v", err)
		}
	})
	t.Run("unreadable file", func(t *testing.T) {
		if os.Geteuid() == 0 {
			t.Skip("root reads a mode-000 file")
		}
		f := newFixture(t, false, map[string]string{"flake.nix": `{ }`, "secret.nix": "{ }"})
		if err := os.Chmod(filepath.Join(f.root, "secret.nix"), 0); err != nil {
			t.Fatal(err)
		}
		_, err := f.run(false)
		if err == nil || !strings.Contains(err.Error(), "secret.nix:") {
			t.Fatalf("want a read error naming the file, got %v", err)
		}
	})
	t.Run("unreadable script", func(t *testing.T) {
		if os.Geteuid() == 0 {
			t.Skip("root reads a mode-000 file")
		}
		f := newFixture(t, false, map[string]string{"flake.nix": `{ }`, "scripts/run.sh": "#!/bin/sh\n"})
		if err := os.Chmod(filepath.Join(f.root, "scripts", "run.sh"), 0); err != nil {
			t.Fatal(err)
		}
		_, err := f.run(false, func(c *config.Config) { c.ScriptGlobs = []string{"scripts/*.sh"} })
		if err == nil || !strings.Contains(err.Error(), "scripts/run.sh:") {
			t.Fatalf("want a read error naming the script, got %v", err)
		}
	})
}

func TestExplainUsedAndUnused(t *testing.T) {
	t.Parallel()
	f := newFixture(t, false, map[string]string{
		"flake.nix": `{ n = "d.nix"; x = import ./a.nix; d = import ./sub/${n}; }`,
		"a.nix":     `{ }`,
		"sub/d.nix": `{ }`,
		"e.nix":     `{ }`,
	})
	res := f.check(false)
	lines, err := res.Explain("a.nix")
	if err != nil {
		t.Fatal(err)
	}
	want := []string{"a.nix: used", "  used by flake.nix:1 (path)"}
	if !slices.Equal(lines, want) {
		t.Fatalf("Explain(a.nix):\n got %q\nwant %q", lines, want)
	}
	lines, _ = res.Explain("e.nix")
	if lines[0] != "e.nix: UNUSED: nothing reaches it from an entrypoint" || lines[1] != "  nothing references it" {
		t.Fatalf("Explain(e.nix): %q", lines)
	}
	lines, _ = res.Explain("flake.nix")
	if !slices.Contains(lines, "  uses a.nix (path)") || !slices.Contains(lines, `  uses sub/d.nix (dynamic import of a file named "d.nix")`) {
		t.Fatalf("Explain(flake.nix) lists what the file uses: %q", lines)
	}
	if _, err := res.Explain("README.md"); err == nil {
		t.Fatal("explaining a path outside the inventory is an error")
	}
}

func TestCensus(t *testing.T) {
	t.Parallel()
	f := newFixture(t, false, map[string]string{
		"flake.nix": `{ imports = [ ./b.nix ./a.nix ]; }`,
		"a.nix":     `{ imports = [ ./b.nix ]; }`,
		"b.nix":     `{ }`,
		"c.nix":     `{ }`,
	})
	rows := f.check(false).Census()
	if len(rows) != 4 || rows[0].Path != "a.nix" || rows[3].Path != "flake.nix" {
		t.Fatalf("census lists every file by path: %+v", rows)
	}
	want := []string{"a.nix:1 (path)", "flake.nix:1 (path)"}
	if !rows[1].Used || !slices.Equal(rows[1].Reasons, want) {
		t.Fatalf("b.nix row: %+v, want reasons %q", rows[1], want)
	}
	if rows[2].Used || len(rows[2].Reasons) != 0 {
		t.Fatalf("c.nix row: %+v", rows[2])
	}
}

func TestResultHelpersOnZeroValue(t *testing.T) {
	t.Parallel()
	var res Result
	if res.Used("x.nix") || res.Census() != nil {
		t.Fatal("a Result that Run did not build answers nothing")
	}
	if _, err := res.Explain("x.nix"); err == nil {
		t.Fatal("Explain on a Result without analysis is an error")
	}
}

func TestStagedScope(t *testing.T) {
	t.Parallel()
	if _, err := exec.LookPath("git"); err != nil {
		t.Skip("git is not installed")
	}
	base := map[string]string{"flake.nix": `{ imports = [ ./a.nix ./z.nix ]; }`, "a.nix": "{ }", "o.nix": "{ }", "z.nix": "{ }"}

	t.Run("a finding already in the tree does not block", func(t *testing.T) {
		f := newFixture(t, true, base)
		f.write("n.nix", "{ }")
		f.write("a.nix", "{ x = 1; }")
		f.git("add", "a.nix")
		res := f.check(true)
		f.wantRules(res, "NIL001 n.nix", "NIL006 n.nix", "NIL001 o.nix")
		if !res.Report.OK || res.Report.Scope != finding.ScopeStaged {
			t.Fatalf("the commit touches a used file only, so it passes: %+v", res.Report)
		}
	})
	t.Run("a finding on a staged path blocks", func(t *testing.T) {
		f := newFixture(t, true, base)
		f.write("n.nix", "{ }")
		f.stage()
		res := f.check(true)
		f.wantRules(res, "NIL001 n.nix", "NIL001 o.nix")
		if res.Report.OK {
			t.Fatal("the commit adds an orphan, so it fails")
		}
		for _, x := range res.Report.Findings {
			want := x.Path == "n.nix"
			if x.InDiff != want {
				t.Fatalf("%s InDiff = %v, want %v", x.Path, x.InDiff, want)
			}
		}
	})
	t.Run("a removal widens the judgment", func(t *testing.T) {
		f := newFixture(t, true, base)
		f.git("rm", "-q", "z.nix")
		res := f.check(true)
		f.wantRules(res, "NIL005 flake.nix", "NIL001 o.nix")
		if res.Report.OK || !res.Report.Findings[0].InDiff || !res.Report.Findings[1].InDiff {
			t.Fatalf("a removal makes the commit answer for every finding, the older orphan included: %+v", res.Report.Findings)
		}
	})
	t.Run("an untracked file referenced by a staged file blocks", func(t *testing.T) {
		f := newFixture(t, true, map[string]string{"flake.nix": `{ }`})
		f.write("u.nix", "{ }")
		f.write("flake.nix", `{ imports = [ ./u.nix ]; }`)
		f.git("add", "flake.nix")
		res := f.check(true)
		if status := f.git("status", "--short", "flake.nix"); !strings.HasPrefix(status, "M ") {
			t.Fatalf("flake.nix must be staged modified, status %q", status)
		}
		f.wantRules(res, "NIL006 u.nix")
		if res.Report.OK || !res.Report.Findings[0].InDiff {
			t.Fatalf("the commit references a file it does not add: %+v", res.Report)
		}
	})
	t.Run("an untracked orphan of another session does not block", func(t *testing.T) {
		f := newFixture(t, true, map[string]string{"flake.nix": `{ imports = [ ./a.nix ]; }`, "a.nix": "{ imports = [ ./b.nix ]; }", "b.nix": "{ }"})
		f.write("u.nix", "{ }")
		f.write("a.nix", "{ imports = [ ./b.nix ]; x = 1; }")
		f.git("add", "a.nix")
		res := f.check(true)
		f.wantRules(res, "NIL001 u.nix", "NIL006 u.nix")
		if !res.Report.OK {
			t.Fatalf("nothing of this commit touches u.nix: %+v", res.Report)
		}
	})
	t.Run("a file removed from the index but left on disk blocks", func(t *testing.T) {
		f := newFixture(t, true, map[string]string{"flake.nix": `{ imports = [ ./a.nix ]; }`, "a.nix": "{ }", "k.nix": "{ }"})
		f.git("rm", "-q", "--cached", "k.nix")
		res := f.check(true)
		f.wantRules(res, "NIL001 k.nix", "NIL006 k.nix")
		if res.Report.Findings[0].InDiff != true || res.Report.OK {
			t.Fatalf("the commit drops k.nix from the repository while it stays on disk: %+v", res.Report.Findings)
		}
	})
	t.Run("a rename that breaks nothing passes", func(t *testing.T) {
		f := newFixture(t, true, map[string]string{"flake.nix": `{ imports = [ ./a.nix ]; }`, "a.nix": "{ }"})
		f.git("mv", "a.nix", "b.nix")
		f.write("flake.nix", `{ imports = [ ./b.nix ]; }`)
		f.stage()
		if res := f.check(true); !res.Report.OK {
			t.Fatalf("the rename is complete: %+v", res.Report)
		}
	})
}

func TestStagedScopeNeedsGit(t *testing.T) {
	t.Parallel()
	f := newFixture(t, false, map[string]string{"flake.nix": "{ }"})
	_, err := f.run(true)
	if err == nil || !strings.Contains(err.Error(), "not a git checkout") {
		t.Fatalf("want a no-git error, got %v", err)
	}
}
