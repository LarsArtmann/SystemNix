package lint

import (
	"strings"
	"testing"
)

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

// invalidDeclarationHeader prepends the directive line to the given fields.
func invalidDeclarationHeader(fields string) string {
	return "# nix-import-lint: intentional-orphan\n" + fields
}

var invalidDeclarationCases = []struct {
	name   string
	header string
	want   []string
}{
	{"short reason", invalidDeclarationHeader("# reason: reference only\n# lift: the migration ends or is abandoned\n# since: 2026-11-01\n"), []string{`field "reason" is too short (14 characters, at least 20)`}},
	{"placeholder reason", invalidDeclarationHeader("# reason: TODO\n# lift: the migration ends or is abandoned\n# since: 2026-11-01\n"), []string{`field "reason" is a placeholder`}},
	{"missing lift", invalidDeclarationHeader("# reason: kept as the reference setup for the migration\n# since: 2026-11-01\n"), []string{`field "lift" is missing`}},
	{"short lift", invalidDeclarationHeader("# reason: kept as the reference setup for the migration\n# lift: deleted\n# since: 2026-11-01\n"), []string{`field "lift" is too short`}},
	{"missing since", invalidDeclarationHeader("# reason: kept as the reference setup for the migration\n# lift: the migration ends or is abandoned\n"), []string{`field "since" is missing`}},
	{"future since", invalidDeclarationHeader("# reason: kept as the reference setup for the migration\n# lift: the migration ends or is abandoned\n# since: 2027-01-01\n"), []string{`field "since" is 2027-01-01, which is in the future`}},
	{"bad until", invalidDeclarationHeader("# reason: kept as the reference setup for the migration\n# lift: the migration ends or is abandoned\n# since: 2026-11-01\n# until: soon\n"), []string{`field "until" is "soon", expected 2006-01-02`}},
	{"unknown field", invalidDeclarationHeader("# reason: kept as the reference setup for the migration\n# lift: the migration ends or is abandoned\n# since: 2026-11-01\n# becAUSE: no\n"), []string{`unknown field "because"`}},
	{"field given twice", invalidDeclarationHeader("# reason: kept as the reference setup for the migration\n# lift: the migration ends or is abandoned\n# since: 2026-11-01\n# since: 2026-11-02\n"), []string{`field "since" is given twice`}},
	{"unknown directive", "# nix-import-lint: ignore\n", []string{`unknown directive "ignore"`}},
	{"misspelled directive", "# nix-import-lint: intentional-orphen\n", []string{`unknown directive "intentional-orphen"`}},
	{"dashed tool name", "# nix import lint: intentional-orphan\n", []string{"malformed directive"}},
}

func TestInvalidDeclarations(t *testing.T) {
	t.Parallel()
	for _, tc := range invalidDeclarationCases {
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
