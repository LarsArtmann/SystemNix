package lint

import (
	"strings"
	"testing"

	"github.com/larsartmann/systemnix/nix-import-lint/internal/config"
)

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

var notUseCases = []struct {
	name string
	src  string
}{
	{"comment mention", "# import ./x.nix\n{ }"},
	{"string prose mention", `{ doc = "see x.nix"; }`},
	{"bare root path", `{ src = ./.; }`},
	{"root without a path", `{ r = root; }`},
}

var useCases = []struct {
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

func TestWhatCountsAsAUse(t *testing.T) {
	t.Parallel()
	for _, tc := range notUseCases {
		t.Run(tc.name+" does not use x.nix", func(t *testing.T) {
			f := newFixture(t, false, map[string]string{"flake.nix": tc.src, "x.nix": "{ }"})
			f.wantRules(f.check(false), "NIL001 x.nix")
		})
	}
	for _, tc := range useCases {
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
