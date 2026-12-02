package config

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

var defaultConfigSrc = `{
  // entrypoints default to flake.nix
  "scriptGlobs": ["scripts/**/*.sh"], /* block comment */
  "discovery": [
    { "dir": "modules/nixos/services", "exclude": ["_*.nix"], "declaredIn": "flake.nix" }
  ],
  "fixHints": [{ "glob": "flake/parts/**", "hint": "add one imports line to flake.nix" }]
}`

func TestLoad(t *testing.T) {
	t.Parallel()
	dir := t.TempDir()
	file := filepath.Join(dir, FileName)
	if err := os.WriteFile(file, []byte(defaultConfigSrc), 0o644); err != nil {
		t.Fatal(err)
	}
	cfg, err := Load(file)
	if err != nil {
		t.Fatalf("Load: %v", err)
	}
	if len(cfg.Entrypoints) != 1 || cfg.Entrypoints[0] != "flake.nix" {
		t.Fatalf("entrypoints = %q, want the default", cfg.Entrypoints)
	}
	if len(cfg.RootAliases) != 3 {
		t.Fatalf("rootAliases = %q, want the defaults", cfg.RootAliases)
	}
	if len(cfg.Discovery) != 1 || cfg.Discovery[0].DeclaredIn != "flake.nix" {
		t.Fatalf("discovery = %+v", cfg.Discovery)
	}
	if got := cfg.Hint("flake/parts/checks/x.nix"); got != "add one imports line to flake.nix" {
		t.Fatalf("Hint = %q", got)
	}
	if got := cfg.Hint("lib/x.nix"); got == "add one imports line to flake.nix" {
		t.Fatalf("Hint matched the wrong path: %q", got)
	}
}

var loadRejectsCases = []struct {
	name string
	src  string
	want string
}{
	{"not json", `{ "entrypoints": [ },`, "not a valid configuration"},
	{"unknown shape", `{ "entrypoint": [] }`, `unknown field "entrypoint"`},
	{"discovery without declaredIn", `{"discovery":[{"dir":"a"}]}`, `no "declaredIn"`},
	{"discovery dir empty", `{"discovery":[{"declaredIn":"flake.nix"}]}`, `no "dir"`},
	{"declaredIn not nix", `{"discovery":[{"dir":"a","declaredIn":"README.md"}]}`, "is not a .nix file"},
	{"bad exclude pattern", `{"exclude":["[a"]}`, "bad exclude pattern"},
	{"bad script glob", `{"scriptGlobs":["a/["]}`, "bad scriptGlobs pattern"},
	{"fix hint without hint", `{"fixHints":[{"glob":"a/**"}]}`, `needs a "glob" and a "hint"`},
	{"empty entrypoint", `{"entrypoints":[""]}`, "an entry is empty"},
}

func TestLoad_Rejects(t *testing.T) {
	t.Parallel()
	for _, tc := range loadRejectsCases {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			file := filepath.Join(t.TempDir(), FileName)
			if err := os.WriteFile(file, []byte(tc.src), 0o644); err != nil {
				t.Fatal(err)
			}
			_, err := Load(file)
			if err == nil {
				t.Fatalf("Load accepted %s", tc.src)
			}
			if tc.want != "" && !strings.Contains(err.Error(), tc.want) {
				t.Fatalf("Load error = %q, want it to contain %q", err, tc.want)
			}
		})
	}
}

func TestStripComments_KeepsURLs(t *testing.T) {
	t.Parallel()
	src := []byte("{ \"a\": \"http://x/y\", // c\n \"b\": 1 }")
	got := string(stripComments(src))
	if strings.Contains(got, "http") && strings.Contains(got, "/ c") {
		t.Fatalf("stripComments ate a URL: %q", got)
	}
	if !strings.Contains(got, `"a": "http://x/y"`) {
		t.Fatalf("stripComments changed a string: %q", got)
	}
}
