package lint

import (
	"slices"
	"strings"
	"testing"

	"github.com/larsartmann/systemnix/nix-import-lint/internal/config"
	"github.com/larsartmann/systemnix/nix-import-lint/internal/finding"
)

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
