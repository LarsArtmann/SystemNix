package inventory

import (
	"bytes"
	"fmt"
	"os"
	"path/filepath"
	"slices"
)

// Change is what the git index does to a path, relative to HEAD.
type Change uint8

const (
	// Added is a path HEAD does not have.
	Added Change = iota + 1
	// Modified is a path whose content or type differs from HEAD.
	Modified
	// Deleted is a path the commit takes away.
	Deleted
	// Renamed is the new name of a path HEAD has under another name.
	Renamed
	// Copied is a new path whose content HEAD has under another name.
	Copied
)

func (c Change) String() string {
	switch c {
	case Added:
		return "added"
	case Modified:
		return "modified"
	case Deleted:
		return "deleted"
	case Renamed:
		return "renamed"
	case Copied:
		return "copied"
	}
	return "unknown"
}

// Commit is the set of staged changes of a git checkout.
type Commit struct {
	// Changes is keyed by path; a rename is keyed by its new name.
	Changes map[string]Change
	// Removed lists every path the commit takes away: deletions and the
	// old names of renames, sorted. A commit that removes a path can
	// break a reference anywhere, so its presence widens the judgment.
	Removed []string
}

// Staged returns the changes staged in the git checkout at root. Paths
// are relative to root. An unmerged index is an error: there is no
// single commit to judge while a conflict is open.
func Staged(root string) (*Commit, error) {
	if _, err := os.Stat(filepath.Join(root, ".git")); err != nil {
		return nil, fmt.Errorf("root %s is not a git checkout, so there is no staged commit to judge", root)
	}
	out, err := gitOutput(root, "diff", "--cached", "--name-status", "-z", "-M", "--relative")
	if err != nil {
		return nil, fmt.Errorf("the staged changes of %s could not be listed: %w", root, err)
	}
	return parseStatus(out)
}

// parseStatus reads `git diff --name-status -z`: status, path, and for a
// rename or copy the old path first.
func parseStatus(out []byte) (*Commit, error) {
	commit := &Commit{Changes: map[string]Change{}}
	fields := bytes.Split(out, []byte{0})
	if len(fields) > 0 && len(fields[len(fields)-1]) == 0 {
		fields = fields[:len(fields)-1]
	}
	for i := 0; i < len(fields); {
		status := fields[i]
		i++
		if len(status) == 0 {
			return nil, fmt.Errorf("git printed an empty change status: %q", out)
		}
		if i >= len(fields) {
			return nil, fmt.Errorf("git printed a change without a path: %q", out)
		}
		letter := status[0]
		p := string(fields[i])
		i++
		change, err := changeOf(letter)
		if err != nil {
			return nil, err
		}
		if change == Renamed || change == Copied {
			if i >= len(fields) {
				return nil, fmt.Errorf("git printed a truncated rename: %q", out)
			}
			if change == Renamed {
				commit.Removed = append(commit.Removed, p)
			}
			p = string(fields[i])
			i++
		}
		if change == Deleted {
			commit.Removed = append(commit.Removed, p)
		}
		commit.Changes[p] = change
	}
	slices.Sort(commit.Removed)
	return commit, nil
}

func changeOf(letter byte) (Change, error) {
	switch letter {
	case 'A':
		return Added, nil
	case 'M', 'T':
		return Modified, nil
	case 'D':
		return Deleted, nil
	case 'R':
		return Renamed, nil
	case 'C':
		return Copied, nil
	case 'U':
		return 0, fmt.Errorf("the git index has an unmerged path: resolve the conflict, then run again")
	}
	return 0, fmt.Errorf("git printed an unknown change status %q", letter)
}
