package lint

import (
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"

	"github.com/larsartmann/systemnix/nix-import-lint/internal/config"
)

var runFailsClosedCases = []struct {
	name string
	run  func(t *testing.T)
}{
	{"missing entrypoint", func(t *testing.T) {
		f := newFixture(t, false, map[string]string{"flake.nix": `{ }`, "nope.nix": "{ }"})
		f.remove("nope.nix")
		_, err := f.run(false, func(c *config.Config) { c.Entrypoints = []string{"flake.nix", "nope.nix"} })
		if err == nil || !strings.Contains(err.Error(), "entrypoint nope.nix is not a .nix file") {
			t.Fatalf("want an entrypoint error, got %v", err)
		}
	}},
	{"no .nix files", func(t *testing.T) {
		f := newFixture(t, false, map[string]string{"README.md": "no nix here"})
		_, err := f.run(false, func(c *config.Config) { c.Entrypoints = nil })
		if err == nil || !strings.Contains(err.Error(), "no .nix files under") {
			t.Fatalf("want an empty-tree error, got %v", err)
		}
	}},
	{"unlexable file", func(t *testing.T) {
		f := newFixture(t, false, map[string]string{"flake.nix": `{ }`, "broken.nix": "{ x = \"never closed;\n"})
		_, err := f.run(false)
		if err == nil || !strings.Contains(err.Error(), "broken.nix:1:") || !strings.Contains(err.Error(), "no verdict is possible") {
			t.Fatalf("want a lex error naming the file, got %v", err)
		}
	}},
	{"invalid configuration", func(t *testing.T) {
		f := newFixture(t, false, map[string]string{"flake.nix": `{ }`})
		_, err := f.run(false, func(c *config.Config) { c.Exclude = []string{"[unclosed"} })
		if err == nil || !strings.Contains(err.Error(), "invalid configuration") {
			t.Fatalf("want a configuration error, got %v", err)
		}
	}},
	{"unreadable file", func(t *testing.T) {
		if os.Geteuid() == 0 {
			t.Skip("root reads a mode-000 file")
		}
		f := newFixture(t, false, map[string]string{"flake.nix": `{ }`, "secret.nix": "{ }"})
		if err := os.Chmod(filepath.Join(f.root, "secret.nix"), 0); err != nil {
			t.Fatal(err)
		}
		_, err := f.run(false)
		if err == nil || !strings.Contains(err.Error(), "secret.nix:") {
			t.Fatalf("want a read error naming the file, got %v", err)
		}
	}},
	{"unreadable script", func(t *testing.T) {
		if os.Geteuid() == 0 {
			t.Skip("root reads a mode-000 file")
		}
		f := newFixture(t, false, map[string]string{"flake.nix": `{ }`, "scripts/run.sh": "#!/bin/sh\n"})
		if err := os.Chmod(filepath.Join(f.root, "scripts", "run.sh"), 0); err != nil {
			t.Fatal(err)
		}
		_, err := f.run(false, func(c *config.Config) { c.ScriptGlobs = []string{"scripts/*.sh"} })
		if err == nil || !strings.Contains(err.Error(), "scripts/run.sh:") {
			t.Fatalf("want a read error naming the script, got %v", err)
		}
	}},
}

func TestRunFailsClosed(t *testing.T) {
	t.Parallel()
	for _, tc := range runFailsClosedCases {
		t.Run(tc.name, tc.run)
	}
}

func TestExplainUsedAndUnused(t *testing.T) {
	t.Parallel()
	f := newFixture(t, false, map[string]string{
		"flake.nix": `{ n = "d.nix"; x = import ./a.nix; d = import ./sub/${n}; }`,
		"a.nix":     `{ }`,
		"sub/d.nix": `{ }`,
		"e.nix":     `{ }`,
	})
	res := f.check(false)
	lines, err := res.Explain("a.nix")
	if err != nil {
		t.Fatal(err)
	}
	want := []string{"a.nix: used", "  used by flake.nix:1 (path)"}
	if !slices.Equal(lines, want) {
		t.Fatalf("Explain(a.nix):\n got %q\nwant %q", lines, want)
	}
	lines, _ = res.Explain("e.nix")
	if lines[0] != "e.nix: UNUSED: nothing reaches it from an entrypoint" || lines[1] != "  nothing references it" {
		t.Fatalf("Explain(e.nix): %q", lines)
	}
	lines, _ = res.Explain("flake.nix")
	if !slices.Contains(lines, "  uses a.nix (path)") || !slices.Contains(lines, `  uses sub/d.nix (dynamic import of a file named "d.nix")`) {
		t.Fatalf("Explain(flake.nix) lists what the file uses: %q", lines)
	}
	if _, err := res.Explain("README.md"); err == nil {
		t.Fatal("explaining a path outside the inventory is an error")
	}
}

func TestCensus(t *testing.T) {
	t.Parallel()
	f := newFixture(t, false, map[string]string{
		"flake.nix": `{ imports = [ ./b.nix ./a.nix ]; }`,
		"a.nix":     `{ imports = [ ./b.nix ]; }`,
		"b.nix":     `{ }`,
		"c.nix":     `{ }`,
	})
	rows := f.check(false).Census()
	if len(rows) != 4 || rows[0].Path != "a.nix" || rows[3].Path != "flake.nix" {
		t.Fatalf("census lists every file by path: %+v", rows)
	}
	want := []string{"a.nix:1 (path)", "flake.nix:1 (path)"}
	if !rows[1].Used || !slices.Equal(rows[1].Reasons, want) {
		t.Fatalf("b.nix row: %+v, want reasons %q", rows[1], want)
	}
	if rows[2].Used || len(rows[2].Reasons) != 0 {
		t.Fatalf("c.nix row: %+v", rows[2])
	}
}

func TestResultHelpersOnZeroValue(t *testing.T) {
	t.Parallel()
	var res Result
	if res.Used("x.nix") || res.Census() != nil {
		t.Fatal("a Result that Run did not build answers nothing")
	}
	if _, err := res.Explain("x.nix"); err == nil {
		t.Fatal("Explain on a Result without analysis is an error")
	}
}
