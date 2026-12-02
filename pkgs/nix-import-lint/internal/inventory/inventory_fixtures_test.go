package inventory

import "testing"

// seedCheckout creates the committed baseline of the checkout test: five
// files, three scripts, an ignore list.
func seedCheckout(t *testing.T, root string) {
	t.Helper()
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
}

// putUntrackedExtras adds the files a checkout gains after its base commit.
func putUntrackedExtras(t *testing.T, root string) {
	t.Helper()
	put(t, root, "new.nix", "{ }")
	put(t, root, "ignored/x.nix", "{ }")
	put(t, root, "y.local.nix", "{ }")
	put(t, root, "notes.txt", "not nix")
}

// seedStagedRepo commits five .nix files so a second index state can be staged.
func seedStagedRepo(t *testing.T, root string) {
	t.Helper()
	for p, src := range map[string]string{"a.nix": "{ a = 1; }", "b.nix": "{ b = 1; }", "c.nix": "{ c = 1; }", "d.nix": "{ d = 1; }", "keep.nix": "{ keep = 1; }"} {
		put(t, root, p, src)
	}
	gitAt(t, root, "init", "-q")
	gitAt(t, root, "add", "-A")
	gitAt(t, root, "commit", "-q", "-m", "base")
}

// stageWorkingChanges modifies, adds, renames, deletes and leaves one file unstaged.
func stageWorkingChanges(t *testing.T, root string) {
	t.Helper()
	put(t, root, "a.nix", "{ x = 1; }")
	gitAt(t, root, "add", "a.nix")
	put(t, root, "new.nix", "{ brand = 1; unlike = true; }")
	gitAt(t, root, "add", "new.nix")
	gitAt(t, root, "mv", "b.nix", "renamed.nix")
	gitAt(t, root, "rm", "-q", "c.nix")
	put(t, root, "unstaged.nix", "{ }")
}

// wantChanges fails unless the commit carries exactly the wanted changes.
func wantChanges(t *testing.T, commit *Commit, want map[string]Change) {
	t.Helper()
	if len(commit.Changes) != len(want) {
		t.Fatalf("changes: %+v", commit.Changes)
	}
	for p, c := range want {
		if commit.Changes[p] != c {
			t.Fatalf("%s: got %v, want %v", p, commit.Changes[p], c)
		}
	}
}
