package glob

import "testing"

func TestMatch(t *testing.T) {
	t.Parallel()
	cases := []struct {
		pattern string
		name    string
		want    bool
	}{
		{"flake.nix", "flake.nix", true},
		{"flake.nix", "lib/ports.nix", false},
		{"*.nix", "flake.nix", true},
		{"*.nix", "lib/ports.nix", false},
		{"lib/*.nix", "lib/ports.nix", true},
		{"lib/*.nix", "lib/systemd/x.nix", false},
		{"flake/parts/**", "flake/parts/pkgs.nix", true},
		{"flake/parts/**", "flake/parts/checks/lint-static.nix", true},
		{"flake/parts/**", "flake/parts", false},
		{"flake/parts/**", "flake.nix", false},
		{"modules/nixos/*/_*.nix", "modules/nixos/services/_signoz-alerts.nix", true},
		{"modules/nixos/*/_*.nix", "modules/nixos/services/caddy.nix", false},
		{"tests/test-?.nix", "tests/test-a.nix", true},
		{"tests/test-?.nix", "tests/test-ab.nix", false},
		{"scripts/**/*.sh", "scripts/deploy.sh", true},
		{"scripts/**/*.sh", "scripts/lib/eval-relevant-paths.sh", true},
		{"scripts/**/*.sh", "scripts/lib/x/y.sh", true},
		{"scripts/**/*.sh", "docs/deploy.sh", false},
		{".githooks/*", ".githooks/pre-commit", true},
		{".githooks/*", ".githooks/nested/x", false},
		{"_*.nix", "_forgejo-scripts.nix", true},
		{"_*.nix", "caddy.nix", false},
		{"**", "a/b/c.nix", true},
		{"**", "a", true},
	}
	for _, tc := range cases {
		m, err := Compile(tc.pattern)
		if err != nil {
			t.Fatalf("Compile(%q): %v", tc.pattern, err)
		}
		if got := m.Match(tc.name); got != tc.want {
			t.Errorf("Match(%q, %q) = %v, want %v", tc.pattern, tc.name, got, tc.want)
		}
	}
}

func TestCompile_RejectsBadPattern(t *testing.T) {
	t.Parallel()
	if _, err := Compile("lib/[a-.nix"); err == nil {
		t.Fatal("Compile accepted a malformed character class")
	}
}
