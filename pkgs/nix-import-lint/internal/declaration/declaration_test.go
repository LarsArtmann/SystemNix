package declaration

import (
	"testing"
	"time"

	"github.com/larsartmann/systemnix/nix-import-lint/internal/nixlex"
)

var now = time.Date(2026, 12, 1, 9, 0, 0, 0, time.UTC)

const good = `
# nix-import-lint: intentional-orphan
# reason: template flake copied into new Go repos; nothing in this repo may import it
# lift: delete this file together with the templates/ directory
# since: 2026-12-01
{ }
`

func find(src string) []Declaration {
	toks, _ := nixlex.Lex([]byte(src))
	return Find("x.nix", toks, now)
}

func TestFind_Valid(t *testing.T) {
	t.Parallel()
	got := find(good)
	if len(got) != 1 {
		t.Fatalf("declarations = %d, want 1", len(got))
	}
	d := got[0]
	if d.Status() != Valid || len(d.Problems) != 0 {
		t.Fatalf("status = %v with problems %q, want Valid", d.Status(), d.Problems)
	}
	if d.Line != 2 || d.Reason == "" || d.Lift == "" || d.Since != "2026-12-01" {
		t.Fatalf("declaration = %+v", d)
	}
}

func TestFind_Until(t *testing.T) {
	t.Parallel()
	cases := []struct {
		name  string
		until string
		want  Status
	}{
		{"day still running", "2026-12-01", Valid},
		{"tomorrow", "2026-12-02", Valid},
		{"yesterday", "2026-11-30", Expired},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			src := "# nix-import-lint: intentional-orphan\n" +
				"# reason: temporarily unwired while the consumer module is rewritten\n" +
				"# lift: wire it into flake.nix once modules/nixos/services/x.nix lands\n" +
				"# since: 2026-11-20\n# until: " + tc.until + "\n{ }\n"
			got := find(src)
			if len(got) != 1 || got[0].Status() != tc.want {
				t.Fatalf("until %s: status = %v (%q), want %v", tc.until, got[0].Status(), got[0].Problems, tc.want)
			}
		})
	}
}

func TestFind_Invalid(t *testing.T) {
	t.Parallel()
	cases := []struct {
		name string
		src  string
		want string
	}{
		{
			"no fields",
			"# nix-import-lint: intentional-orphan\n{ }\n",
			`field "reason" is missing`,
		},
		{
			"one-word reason",
			"# nix-import-lint: intentional-orphan\n# reason: tmp\n# lift: wire it into flake.nix next week\n# since: 2026-12-01\n",
			`field "reason" is too short`,
		},
		{
			"placeholder lift",
			"# nix-import-lint: intentional-orphan\n# reason: a helper that no module imports while the migration runs\n# lift: TODO\n# since: 2026-12-01\n",
			`field "lift" is a placeholder ("TODO")`,
		},
		{
			"misspelled field",
			"# nix-import-lint: intentional-orphan\n# resaon: a helper that no module imports while the migration runs\n# lift: wire it into flake.nix next week\n# since: 2026-12-01\n",
			`unknown field "resaon"`,
		},
		{
			"unknown directive kind",
			"# nix-import-lint: orphan\n# reason: a helper that no module imports while the migration runs\n# lift: wire it into flake.nix next week\n# since: 2026-12-01\n",
			`unknown directive "orphan"`,
		},
		{
			"malformed header",
			"# nix-import-lint intentional-orphan\n",
			"malformed directive",
		},
		{
			"misspelled tool name",
			"# niximportlint: intentional-orphan\n",
			"malformed directive",
		},
		{
			"bad since",
			"# nix-import-lint: intentional-orphan\n# reason: a helper that no module imports while the migration runs\n# lift: wire it into flake.nix next week\n# since: 2026-13-40\n",
			`field "since" is "2026-13-40", expected 2006-01-02`,
		},
		{
			"since in the future",
			"# nix-import-lint: intentional-orphan\n# reason: a helper that no module imports while the migration runs\n# lift: wire it into flake.nix next week\n# since: 2027-01-01\n",
			`field "since" is 2027-01-01, which is in the future`,
		},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			got := find(tc.src)
			if len(got) != 1 || got[0].Status() != Invalid {
				t.Fatalf("declarations = %+v, want one Invalid", got)
			}
			if !contains(got[0].Problems, tc.want) {
				t.Fatalf("problems = %q, want one containing %q", got[0].Problems, tc.want)
			}
		})
	}
}

func TestFind_IgnoresUnrelatedComments(t *testing.T) {
	t.Parallel()
	src := "# nix-import-lint is the linter that guards this file\n# reason: not a directive, there is no header\n# NixImportLint checks every .nix file\n{ }\n"
	if got := find(src); got != nil {
		t.Fatalf("declarations = %+v, want none", got)
	}
}

func TestFind_BlockEndsAtBlankLine(t *testing.T) {
	t.Parallel()
	src := "# nix-import-lint: intentional-orphan\n# reason: a helper that no module imports while the migration runs\n\n# lift: wire it into flake.nix next week\n"
	got := find(src)
	if len(got) != 1 {
		t.Fatalf("declarations = %+v, want 1", got)
	}
	if !contains(got[0].Problems, `field "lift" is missing`) {
		t.Fatalf("problems = %q, want the lift field reported missing", got[0].Problems)
	}
}

func TestFind_NotInBlockComments(t *testing.T) {
	t.Parallel()
	if got := find("/* nix-import-lint: intentional-orphan */\n"); got != nil {
		t.Fatalf("declarations = %+v, want none: a block comment is not a directive", got)
	}
}

func TestFind_ProseInsideStringIsNotADirective(t *testing.T) {
	t.Parallel()
	src := "x = ''\n  # nix-import-lint: intentional-orphan\n'';\n"
	if got := find(src); got != nil {
		t.Fatalf("declarations = %+v, want none", got)
	}
}

func contains(list []string, want string) bool {
	for _, s := range list {
		if len(s) >= len(want) && s[:len(want)] == want {
			return true
		}
	}
	return false
}
