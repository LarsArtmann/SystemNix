package glob

import "testing"

func TestMatchAny(t *testing.T) {
	t.Parallel()
	cases := []struct {
		name     string
		patterns []string
		path     string
		want     bool
	}{
		{"no patterns match nothing", nil, "a.nix", false},
		{"first of several", []string{"lib/*", "a.nix"}, "a.nix", true},
		{"second of several", []string{"lib/*", "a.nix"}, "a.nix", true},
		{"none of several", []string{"lib/*", "b.nix"}, "a.nix", false},
		{"a double star in the middle", []string{"a/**/z.nix"}, "a/b/c/z.nix", true},
		{"a double star matches zero segments", []string{"a/**/z.nix"}, "a/z.nix", true},
		{"a character class", []string{"[abc].nix"}, "b.nix", true},
		{"a character class miss", []string{"[abc].nix"}, "d.nix", false},
	}
	for _, tc := range cases {
		if got, err := MatchAny(tc.patterns, tc.path); err != nil || got != tc.want {
			t.Errorf("MatchAny(%q, %q) = %v, %v; want %v", tc.patterns, tc.path, got, err, tc.want)
		}
	}
	if _, err := MatchAny([]string{"ok", "a[b"}, "a.nix"); err == nil {
		t.Error("a broken pattern is an error even when an earlier one could match")
	}
}
