package lint

import (
	"os/exec"
	"strings"
	"testing"

	"github.com/larsartmann/systemnix/nix-import-lint/internal/config"
	"github.com/larsartmann/systemnix/nix-import-lint/internal/finding"
)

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

const staleDiscoveryNames = `{ d = ./modules; l = builtins.readDir ./modules; }`

var staleDiscoveryCases = []struct {
	name  string
	files map[string]string
	rule  config.Discovery
	want  []string
}{
	{"directory gone",
		map[string]string{"flake.nix": staleDiscoveryNames},
		config.Discovery{Dir: "modules/zzz", DeclaredIn: "flake.nix"},
		[]string{"directory modules/zzz does not exist", "flake.nix never names modules/zzz as a path", "the rule imports no file"}},
	{"declaring file gone",
		map[string]string{"flake.nix": staleDiscoveryNames, "modules/a.nix": "{ }"},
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
		map[string]string{"flake.nix": staleDiscoveryNames, "modules/a.nix": "{ }"},
		config.Discovery{Dir: "modules", DeclaredIn: "flake.nix", Exclude: []string{"x_*.nix"}},
		[]string{`exclusion "x_*.nix" has no evidence: no string literal "x_" in flake.nix`}},
	{"empty directory",
		map[string]string{"flake.nix": staleDiscoveryNames},
		config.Discovery{Dir: "modules", DeclaredIn: "flake.nix"},
		[]string{"the rule imports no file"}},
}

func TestStaleDiscoveryRules(t *testing.T) {
	t.Parallel()
	for _, tc := range staleDiscoveryCases {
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
