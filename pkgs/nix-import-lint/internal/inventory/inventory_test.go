package inventory

import (
	"os"
	"os/exec"
	"path/filepath"
	"slices"
	"strings"
	"testing"
)

func gitAt(t *testing.T, dir string, args ...string) string {
	t.Helper()
	cmd := exec.Command("git", append([]string{"-C", dir}, args...)...)
	cmd.Env = append(os.Environ(),
		"GIT_CONFIG_GLOBAL=/dev/null", "GIT_CONFIG_NOSYSTEM=1",
		"GIT_AUTHOR_NAME=t", "GIT_AUTHOR_EMAIL=t@example.invalid",
		"GIT_COMMITTER_NAME=t", "GIT_COMMITTER_EMAIL=t@example.invalid")
	out, err := cmd.CombinedOutput()
	if err != nil {
		t.Fatalf("git %s: %v\n%s", strings.Join(args, " "), err, out)
	}
	return string(out)
}

func needGit(t *testing.T) {
	t.Helper()
	if _, err := exec.LookPath("git"); err != nil {
		t.Skip("git is not installed")
	}
}

func put(t *testing.T, root, p, src string) {
	t.Helper()
	full := filepath.Join(root, filepath.FromSlash(p))
	if err := os.MkdirAll(filepath.Dir(full), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(full, []byte(src), 0o644); err != nil {
		t.Fatal(err)
	}
}

func paths(inv *Inventory) []string {
	out := make([]string, 0, len(inv.Files))
	for _, f := range inv.Files {
		out = append(out, f.Path)
	}
	return out
}

func TestLoad_GitCheckoutListsTheIndexPlusUntrackedNotIgnored(t *testing.T) {
	needGit(t)
	root := t.TempDir()
	put(t, root, "flake.nix", "{ }")
	put(t, root, "lib/a.nix", "{ }")
	put(t, root, "deep/nested/b.nix", "{ }")
	put(t, root, "scripts/run.sh", "#!/bin/sh\n")
	put(t, root, ".githooks/pre-commit", "#!/bin/sh\n")
	put(t, root, ".github/workflows/ci.yml", "on: push\n")
	put(t, root, ".gitignore", "ignored/\n*.local.nix\n")
	gitAt(t, root, "init", "-q")
	gitAt(t, root, "add", "-A")
	gitAt(t, root, "commit", "-q", "-m", "base")
	put(t, root, "new.nix", "{ }")
	put(t, root, "ignored/x.nix", "{ }")
	put(t, root, "y.local.nix", "{ }")
	put(t, root, "notes.txt", "not nix")

	inv, err := Load(root, []string{"deep/**"}, []string{"scripts/**/*.sh", ".githooks/*", ".github/workflows/*.yml"})
	if err != nil {
		t.Fatal(err)
	}
	want := []string{"flake.nix", "lib/a.nix", "new.nix"}
	if got := paths(inv); !slices.Equal(got, want) {
		t.Fatalf("files: got %q, want %q", got, want)
	}
	for _, f := range inv.Files {
		if f.Untracked != (f.Path == "new.nix") {
			t.Fatalf("%s Untracked = %v", f.Path, f.Untracked)
		}
	}
	wantScripts := []string{".githooks/pre-commit", ".github/workflows/ci.yml", "scripts/run.sh"}
	if !slices.Equal(inv.Scripts, wantScripts) {
		t.Fatalf("scripts: got %q, want %q", inv.Scripts, wantScripts)
	}
	if !inv.IsNix("new.nix") || inv.IsNix("ignored/x.nix") || inv.IsNix("deep/nested/b.nix") || inv.IsNix("notes.txt") {
		t.Fatal("IsNix answers only for listed .nix files")
	}
}

func TestLoad_WithoutGitWalksTheTree(t *testing.T) {
	root := t.TempDir()
	put(t, root, "flake.nix", "{ }")
	put(t, root, "a.nix", "{ }")
	put(t, root, "node_modules/x.nix", "{ }")
	put(t, root, "README.md", "no")

	inv, err := Load(root, []string{"node_modules/**"}, nil)
	if err != nil {
		t.Fatal(err)
	}
	want := []string{"a.nix", "flake.nix"}
	if got := paths(inv); !slices.Equal(got, want) {
		t.Fatalf("files: got %q, want %q", got, want)
	}
	for _, f := range inv.Files {
		if f.Untracked {
			t.Fatalf("%s: a tree without git has no untracked file", f.Path)
		}
	}
}

func TestLoad_FailsClosed(t *testing.T) {
	t.Run("a .git directory that is not a repository", func(t *testing.T) {
		root := t.TempDir()
		put(t, root, ".git/config", "not a repo")
		put(t, root, "flake.nix", "{ }")
		if _, err := Load(root, nil, nil); err == nil || !strings.Contains(err.Error(), "could not be listed") {
			t.Fatalf("want an error naming git, got %v", err)
		}
	})
	t.Run("a broken exclude pattern", func(t *testing.T) {
		if _, err := Load(t.TempDir(), []string{"[unclosed"}, nil); err == nil {
			t.Fatal("a broken pattern is an error")
		}
	})
	t.Run("a broken script pattern", func(t *testing.T) {
		if _, err := Load(t.TempDir(), nil, []string{"a[b"}); err == nil {
			t.Fatal("a broken pattern is an error")
		}
	})
	t.Run("a missing root", func(t *testing.T) {
		if _, err := Load(filepath.Join(t.TempDir(), "gone"), nil, nil); err == nil {
			t.Fatal("a missing root is an error")
		}
	})
}

func TestInventoryStatAndRead(t *testing.T) {
	root := t.TempDir()
	put(t, root, "flake.nix", "{ x = 1; }")
	put(t, root, "lib/ports.nix", "{ }")
	inv, err := Load(root, nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	if file, dir := inv.Stat("lib"); file || !dir {
		t.Fatalf("lib: file=%v dir=%v", file, dir)
	}
	if file, dir := inv.Stat("lib/ports.nix"); !file || dir {
		t.Fatalf("lib/ports.nix: file=%v dir=%v", file, dir)
	}
	if file, dir := inv.Stat("gone"); file || dir {
		t.Fatalf("gone: file=%v dir=%v", file, dir)
	}
	src, err := inv.Read("flake.nix")
	if err != nil || string(src) != "{ x = 1; }" {
		t.Fatalf("Read: %q, %v", src, err)
	}
	if _, err := inv.Read("gone.nix"); err == nil {
		t.Fatal("reading a missing file is an error")
	}
}

func TestParseStatus(t *testing.T) {
	t.Parallel()
	out := []byte("A\x00added.nix\x00M\x00changed.nix\x00T\x00retyped.nix\x00D\x00gone.nix\x00R100\x00old.nix\x00new.nix\x00C075\x00copied.nix\x00copy.nix\x00")
	commit, err := parseStatus(out)
	if err != nil {
		t.Fatal(err)
	}
	want := map[string]Change{
		"added.nix": Added, "changed.nix": Modified, "retyped.nix": Modified,
		"gone.nix": Deleted, "new.nix": Renamed, "copy.nix": Copied,
	}
	if len(commit.Changes) != len(want) {
		t.Fatalf("changes: %+v", commit.Changes)
	}
	for p, c := range want {
		if commit.Changes[p] != c {
			t.Fatalf("%s: got %v, want %v", p, commit.Changes[p], c)
		}
	}
	if want := []string{"gone.nix", "old.nix"}; !slices.Equal(commit.Removed, want) {
		t.Fatalf("removed: got %q, want %q", commit.Removed, want)
	}
}

func TestParseStatusRejects(t *testing.T) {
	t.Parallel()
	cases := []struct {
		name string
		out  []byte
		want string
	}{
		{"unmerged path", []byte("U\x00both.nix\x00"), "unmerged path"},
		{"unknown status", []byte("Q\x00x.nix\x00"), "unknown change status"},
		{"truncated rename", []byte("R100\x00old.nix\x00"), "truncated rename"},
		{"empty change status", []byte("\x00x.nix\x00"), "empty change status"},
		{"change without a path", []byte("M\x00"), "change without a path"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			_, err := parseStatus(tc.out)
			if err == nil || !strings.Contains(err.Error(), tc.want) {
				t.Fatalf("want an error saying %q, got %v", tc.want, err)
			}
		})
	}
}

func TestStagedReadsTheRealIndex(t *testing.T) {
	needGit(t)
	root := t.TempDir()
	for p, src := range map[string]string{"a.nix": "{ a = 1; }", "b.nix": "{ b = 1; }", "c.nix": "{ c = 1; }", "d.nix": "{ d = 1; }", "keep.nix": "{ keep = 1; }"} {
		put(t, root, p, src)
	}
	gitAt(t, root, "init", "-q")
	gitAt(t, root, "add", "-A")
	gitAt(t, root, "commit", "-q", "-m", "base")

	if commit, err := Staged(root); err != nil || len(commit.Changes) != 0 || len(commit.Removed) != 0 {
		t.Fatalf("a clean index: %+v, %v", commit, err)
	}
	put(t, root, "a.nix", "{ x = 1; }")
	gitAt(t, root, "add", "a.nix")
	put(t, root, "new.nix", "{ brand = 1; unlike = true; }")
	gitAt(t, root, "add", "new.nix")
	gitAt(t, root, "mv", "b.nix", "renamed.nix")
	gitAt(t, root, "rm", "-q", "c.nix")
	put(t, root, "unstaged.nix", "{ }")

	commit, err := Staged(root)
	if err != nil {
		t.Fatal(err)
	}
	want := map[string]Change{"a.nix": Modified, "new.nix": Added, "renamed.nix": Renamed, "c.nix": Deleted}
	if len(commit.Changes) != len(want) {
		t.Fatalf("changes: %+v", commit.Changes)
	}
	for p, c := range want {
		if commit.Changes[p] != c {
			t.Fatalf("%s: got %v, want %v", p, commit.Changes[p], c)
		}
	}
	if want := []string{"b.nix", "c.nix"}; !slices.Equal(commit.Removed, want) {
		t.Fatalf("removed: got %q, want %q", commit.Removed, want)
	}
}

func TestStagedBeforeTheFirstCommit(t *testing.T) {
	needGit(t)
	root := t.TempDir()
	put(t, root, "flake.nix", "{ }")
	gitAt(t, root, "init", "-q")
	gitAt(t, root, "add", "flake.nix")
	commit, err := Staged(root)
	if err != nil {
		t.Fatal(err)
	}
	if commit.Changes["flake.nix"] != Added {
		t.Fatalf("without HEAD every staged path is added: %+v", commit.Changes)
	}
}

func TestStagedNeedsGit(t *testing.T) {
	root := t.TempDir()
	put(t, root, "flake.nix", "{ }")
	if _, err := Staged(root); err == nil || !strings.Contains(err.Error(), "not a git checkout") {
		t.Fatalf("want a no-git error, got %v", err)
	}
	if _, err := Staged(filepath.Join(root, ".git")); err == nil {
		t.Fatal("a .git path that is a file is not a checkout to judge")
	}
}

func TestChangeNames(t *testing.T) {
	t.Parallel()
	for c, want := range map[Change]string{Added: "added", Modified: "modified", Deleted: "deleted", Renamed: "renamed", Copied: "copied", Change(0): "unknown", Change(9): "unknown"} {
		if got := c.String(); got != want {
			t.Fatalf("%d: got %q, want %q", c, got, want)
		}
	}
}
