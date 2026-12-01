// Package inventory lists the files of a repository the way a flake sees
// them: everything in the git index plus untracked files that git does not
// ignore. Without git (a source copy in the Nix store) every file of the
// tree is listed.
package inventory

import (
	"bytes"
	"fmt"
	"io/fs"
	"os"
	"os/exec"
	"path/filepath"
	"slices"
	"strings"

	"github.com/larsartmann/systemnix/nix-import-lint/internal/glob"
)

// File is one .nix file of the repository.
type File struct {
	Path      string // repository-relative, slash-separated
	Untracked bool   // on disk but not in the git index
}
// Inventory is the file set plus a cached view of what exists.
type Inventory struct {
	Root    string
	Files   []File // .nix files, sorted by path
	Scripts []string
	nix     map[string]bool
	stat    map[string]entry
}

type entry struct{ value fs.FileInfo }

// Load lists root. exclude names .nix paths to skip; scriptGlobs match the
// non-Nix files whose text may reference .nix files.
func Load(root string, exclude, scriptGlobs []string) (*Inventory, error) {
	tracked, untracked, err := list(root)
	if err != nil {
		return nil, err
	}
	inv := &Inventory{Root: root, nix: map[string]bool{}, stat: map[string]entry{}}
	for _, p := range tracked {
		inv.nix[p] = true
		if strings.HasSuffix(p, ".nix") {
			skip, err := glob.MatchAny(exclude, p)
			if err != nil {
				return nil, err
			}
			if !skip {
				inv.Files = append(inv.Files, File{Path: p})
			}
		}
	}
	for _, p := range untracked {
		if strings.HasSuffix(p, ".nix") {
			skip, err := glob.MatchAny(exclude, p)
			if err != nil {
				return nil, err
			}
			if !skip {
				inv.Files = append(inv.Files, File{Path: p, Untracked: true})
				inv.nix[p] = true
			}
		}
	}
	for p := range union(tracked, untracked) {
		if ok, err := glob.MatchAny(scriptGlobs, p); err != nil {
			return nil, err
		} else if ok {
			inv.Scripts = append(inv.Scripts, p)
		}
	}
	slices.SortFunc(inv.Files, func(a, b File) int { return strings.Compare(a.Path, b.Path) })
	slices.Sort(inv.Scripts)
	return inv, nil
}

// IsNix reports whether rel is a listed .nix file.
func (inv *Inventory) IsNix(rel string) bool { return inv.nix[rel] }

// Untracked reports whether rel is on disk but outside the git index.
// It is linear in the file count; prefer File.Unmarshal during a walk.

// Stat reports whether rel exists as a file or a directory.
func (inv *Inventory) Stat(rel string) (file, dir bool) {
	e, ok := inv.stat[rel]
	if !ok {
		info, err := os.Stat(filepath.Join(inv.Root, filepath.FromSlash(rel)))
		if err != nil {
			e = entry{value: nil}
		} else {
			e = entry{value: info}
		}
		inv.stat[rel] = e
	}
	if e.value == nil {
		return false, false
	}
	return !e.value.IsDir(), e.value.IsDir()
}

// Read returns the content of rel.
func (inv *Inventory) Read(rel string) ([]byte, error) {
	return os.ReadFile(filepath.Join(inv.Root, filepath.FromSlash(rel)))
}

// list returns tracked and untracked-not-ignored paths, slash-separated.
func list(root string) (tracked, untracked []string, err error) {
	if _, err := os.Stat(filepath.Join(root, ".git")); err != nil {
		paths, err := walk(root)
		return paths, nil, err
	}
	if tracked, err = gitFiles(root, "ls-files", "-z", "--cached"); err != nil {
		return nil, nil, err
	}
	untracked, err = gitFiles(root, "ls-files", "-z", "--others", "--exclude-standard")
	if err != nil {
		return nil, nil, fmt.Errorf("root %s is a git checkout, but its untracked files could not be listed: %w", root, err)
	}
	return tracked, untracked, nil
}

func gitFiles(root string, args ...string) ([]string, error) {
	out, err := gitOutput(root, args...)
	if err != nil {
		return nil, err
	}
	var paths []string
	for _, p := range bytes.Split(out, []byte{0}) {
		if len(p) > 0 {
			paths = append(paths, string(p))
		}
	}
	return paths, nil
}

// gitOutput runs git in root and returns what it printed.
func gitOutput(root string, args ...string) ([]byte, error) {
	cmd := exec.Command("git", append([]string{"-C", root}, args...)...)
	var out bytes.Buffer
	cmd.Stdout = &out
	if err := cmd.Run(); err != nil {
		return nil, err
	}
	return out.Bytes(), nil
}

func walk(root string) ([]string, error) {
	var paths []string
	err := filepath.WalkDir(root, func(p string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if d.IsDir() && d.Name() == ".git" {
			return filepath.SkipDir
		}
		if d.IsDir() {
			return nil
		}
		rel, err := filepath.Rel(root, p)
		if err != nil {
			return err
		}
		paths = append(paths, filepath.ToSlash(rel))
		return nil
	})
	return paths, err
}

func union(a, b []string) map[string]bool {
	out := make(map[string]bool, len(a)+len(b))
	for _, p := range a {
		out[p] = true
	}
	for _, p := range b {
		out[p] = true
	}
	return out
}
