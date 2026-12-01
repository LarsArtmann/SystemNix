package lint

import (
	"testing"

	"github.com/larsartmann/systemnix/nix-import-lint/internal/config"
)

func TestDebugDiscovery(t *testing.T) {
	files := map[string]string{
		"flake.nix": `{ lib, ... }:
let files = lib.filterAttrs (n: v: v == "regular" && lib.hasSuffix ".nix" n && !(lib.hasPrefix "_" n)) (builtins.readDir ./modules);
in { imports = map (f: ./modules/${f}) (lib.attrNames files); }
`,
		"modules/a.nix": "{ }",
		"modules/b.nix": "{ }",
	}
	res := newFixture(t, false, files).check(false, func(c *config.Config) {
		c.Discovery = []config.Discovery{{Dir: "modules", DeclaredIn: "flake.nix", Exclude: []string{"_*.nix"}}}
	})
	for _, r := range res.Census() {
		t.Logf("%v %s <- %q", r.Used, r.Path, r.Reasons)
	}
	t.Logf("summary %+v findings %+v", res.Report.Summary, rules(res))
}
