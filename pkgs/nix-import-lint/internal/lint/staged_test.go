package lint

import (
	"os/exec"
	"strings"
	"testing"

	"github.com/larsartmann/systemnix/nix-import-lint/internal/finding"
)

var stagedScopeBase = map[string]string{"flake.nix": `{ imports = [ ./a.nix ./z.nix ]; }`, "a.nix": "{ }", "o.nix": "{ }", "z.nix": "{ }"}

var stagedScopeCases = []struct {
	name string
	run  func(t *testing.T)
}{
	{"a finding already in the tree does not block", func(t *testing.T) {
		f := newFixture(t, true, stagedScopeBase)
		f.write("n.nix", "{ }")
		f.write("a.nix", "{ x = 1; }")
		f.git("add", "a.nix")
		res := f.check(true)
		f.wantRules(res, "NIL001 n.nix", "NIL006 n.nix", "NIL001 o.nix")
		if !res.Report.OK || res.Report.Scope != finding.ScopeStaged {
			t.Fatalf("the commit touches a used file only, so it passes: %+v", res.Report)
		}
	}},
	{"a finding on a staged path blocks", func(t *testing.T) {
		f := newFixture(t, true, stagedScopeBase)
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
	}},
	{"a removal widens the judgment", func(t *testing.T) {
		f := newFixture(t, true, stagedScopeBase)
		f.git("rm", "-q", "z.nix")
		res := f.check(true)
		f.wantRules(res, "NIL005 flake.nix", "NIL001 o.nix")
		if res.Report.OK || !res.Report.Findings[0].InDiff || !res.Report.Findings[1].InDiff {
			t.Fatalf("a removal makes the commit answer for every finding, the older orphan included: %+v", res.Report.Findings)
		}
	}},
	{"an untracked file referenced by a staged file blocks", func(t *testing.T) {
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
	}},
	{"an untracked orphan of another session does not block", func(t *testing.T) {
		f := newFixture(t, true, map[string]string{"flake.nix": `{ imports = [ ./a.nix ]; }`, "a.nix": "{ imports = [ ./b.nix ]; }", "b.nix": "{ }"})
		f.write("u.nix", "{ }")
		f.write("a.nix", "{ imports = [ ./b.nix ]; x = 1; }")
		f.git("add", "a.nix")
		res := f.check(true)
		f.wantRules(res, "NIL001 u.nix", "NIL006 u.nix")
		if !res.Report.OK {
			t.Fatalf("nothing of this commit touches u.nix: %+v", res.Report)
		}
	}},
	{"a file removed from the index but left on disk blocks", func(t *testing.T) {
		f := newFixture(t, true, map[string]string{"flake.nix": `{ imports = [ ./a.nix ]; }`, "a.nix": "{ }", "k.nix": "{ }"})
		f.git("rm", "-q", "--cached", "k.nix")
		res := f.check(true)
		f.wantRules(res, "NIL001 k.nix", "NIL006 k.nix")
		if res.Report.Findings[0].InDiff != true || res.Report.OK {
			t.Fatalf("the commit drops k.nix from the repository while it stays on disk: %+v", res.Report.Findings)
		}
	}},
	{"a rename that breaks nothing passes", func(t *testing.T) {
		f := newFixture(t, true, map[string]string{"flake.nix": `{ imports = [ ./a.nix ]; }`, "a.nix": "{ }"})
		f.git("mv", "a.nix", "b.nix")
		f.write("flake.nix", `{ imports = [ ./b.nix ]; }`)
		f.stage()
		if res := f.check(true); !res.Report.OK {
			t.Fatalf("the rename is complete: %+v", res.Report)
		}
	}},
}

func TestStagedScope(t *testing.T) {
	t.Parallel()
	if _, err := exec.LookPath("git"); err != nil {
		t.Skip("git is not installed")
	}
	for _, tc := range stagedScopeCases {
		t.Run(tc.name, tc.run)
	}
}

func TestStagedScopeNeedsGit(t *testing.T) {
	t.Parallel()
	f := newFixture(t, false, map[string]string{"flake.nix": "{ }"})
	_, err := f.run(true)
	if err == nil || !strings.Contains(err.Error(), "not a git checkout") {
		t.Fatalf("want a no-git error, got %v", err)
	}
}
