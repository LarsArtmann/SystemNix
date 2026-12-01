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

// entry is a cached stat result; a nil value means the path does not exist.
type entry struct{ value fs.FileInfo }

// Load lists root. exclude names .nix paths to skip; scriptGlobs match the
// non-Nix files whose text may reference .nix files. A pattern that does
// not compile is an error before anything is listed.
func Load(root string, exclude, scriptGlobs []string) (*Inventory, error) {
	if err := compileAll(exclude); err != nil {
		return nil, err
	}
	if err := compileAll(scriptGlobs); err != nil {
		return nil, err
	}
	tracked, untracked, err := list(root)
	if err != nil {
		return nil, err
	}
	inv := &Inventory{Root: root, nix: map[string]bool{}, stat: map[string]entry{}}
	for _, p := range tracked {
		if err := inv.add(p, false, exclude); err != nil {
			return nil, err
		}
	}
	for _, p := range untracked {
		if err := inv.add(p, true, exclude); err != nil {
			return nil, err
		}
	}
	if err := inv.collectScripts(tracked, untracked, scriptGlobs); err != nil {
		return nil, err
	}
	slices.SortFunc(inv.Files, func(a, b File) int { return strings.Compare(a.Path, b.Path) })
	return inv, nil
}

// IsNix reports whether rel is a listed .nix file.
func (inv *Inventory) IsNix(rel string) bool { return inv.nix[rel] }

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

// add records a .nix path the exclusions do not match.
func (inv *Inventory) add(p string, untracked bool, exclude []string) error {
	if !strings.HasSuffix(p, ".nix") {
		return nil
	}
	skip, err := glob.MatchAny(exclude, p)
	if err != nil || skip {
		return err
	}
	inv.Files = append(inv.Files, File{Path: p, Untracked: untracked})
	inv.nix[p] = true
	return nil
}

func (inv *Inventory) collectScripts(tracked, untracked []string, scriptGlobs []string) error {
	seen := map[string]bool{}
	for _, group := range [][]string{tracked, untracked} {
		for _, p := range group {
			seen[p] = true
		}
	}
	paths := make([]string, 0, len(seen))
	for p := range seen {
		paths = append(paths, p)
	}
	slices.Sort(paths)
	for _, p := range paths {
		ok, err := glob.MatchAny(scriptGlobs, p)
		if err != nil {
			return err
		}
		if ok {
			inv.Scripts = append(inv.Scripts, p)
		}
	}
	return nil
}

func compileAll(patterns []string) error {
	for _, p := range patterns {
		if _, err := glob.Compile(p); err != nil {
			return fmt.Errorf("bad pattern %q: %w", p, err)
		}
	}
	return nil
}

// list returns tracked and untracked-not-ignored paths, slash-separated.
func list(root string) (tracked, untracked []string, err error) {
	if _, err := os.Stat(filepath.Join(root, ".git")); err != nil {
		paths, err := walk(root)
		return paths, nil, err
	}
	if tracked, err = gitFiles(root, "ls-files", "-z", "--cached"); err != nil {
		return nil, nil, fmt.Errorf("root %s is a git checkout, but its tracked files could not be listed: %w", root, err)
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
	var out, stderr bytes.Buffer
	cmd.Stdout = &out
	cmd.Stderr = &stderr
	if err := cmd.Run(); err != nil {
		return nil, fmt.Errorf("git %s failed in %s: %w: %s", strings.Join(args, " "), root, err, strings.TrimSpace(stderr.String()))
	}
	return out.Bytes(), nil
}

// walk lists every file below root, skipping any directory named .git.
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
