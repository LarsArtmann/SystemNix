package rule

import (
	"bytes"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"slices"
	"strings"
)

// Toplevel returns the root of the git checkout that holds dir. It fails
// outside a checkout and where git is not installed.
func Toplevel(dir string) (string, error) {
	out, err := gitOutput(dir, "rev-parse", "--show-toplevel")
	return string(bytes.TrimSpace(out)), err
}

// StagedPaths lists the paths the staged commit touches in the git
// checkout at root: added, modified and deleted files, and a renamed or
// copied file under its new name. The paths are relative to root and
// sorted. An unmerged index is an error: there is no single commit to
// judge while a conflict is open.
func StagedPaths(root string) ([]string, error) {
	if _, err := os.Stat(filepath.Join(root, ".git")); err != nil {
		return nil, fmt.Errorf("root %s is not a git checkout, so there is no staged commit to judge", root)
	}
	out, err := gitOutput(root, "diff", "--cached", "--name-status", "-z", "-M")
	if err != nil {
		return nil, fmt.Errorf("the staged changes of %s could not be listed: %w", root, err)
	}
	paths, err := parseStatus(out)
	slices.Sort(paths)
	return paths, err
}

// gitOutput runs git in dir and returns what it wrote to stdout.
func gitOutput(dir string, args ...string) ([]byte, error) {
	cmd := exec.Command("git", append([]string{"-C", dir}, args...)...)
	out, err := cmd.Output()
	if err == nil {
		return out, nil
	}
	return nil, gitFailure(args, err)
}

// gitFailure names the git arguments that failed and what git said.
func gitFailure(args []string, err error) error {
	var exit *exec.ExitError
	if errors.As(err, &exit) && len(exit.Stderr) > 0 {
		return fmt.Errorf("git %s: %w: %s", strings.Join(args, " "), err, bytes.TrimSpace(exit.Stderr))
	}
	return fmt.Errorf("git %s: %w", strings.Join(args, " "), err)
}

// parseStatus reads `git diff --name-status -z`: a status and its path,
// and for a rename or copy the path before and the path now.
func parseStatus(out []byte) ([]string, error) {
	fields := bytes.Split(out, []byte{0})
	if last := len(fields) - 1; last >= 0 && len(fields[last]) == 0 {
		fields = fields[:last]
	}
	var paths []string
	for len(fields) > 0 {
		path, rest, err := nextChange(out, fields)
		if err != nil {
			return nil, err
		}
		paths = append(paths, path)
		fields = rest
	}
	return paths, nil
}

// nextChange reads one record of the staged diff: the path it concerns
// now, and the fields behind it.
func nextChange(out []byte, fields [][]byte) (string, [][]byte, error) {
	if len(fields) < 2 || len(fields[0]) == 0 {
		return "", nil, fmt.Errorf("git printed a change without a status and a path: %q", out)
	}
	status, fields := fields[0], fields[1:]
	switch status[0] {
	case 'U':
		return "", nil, errors.New("the git index has an unmerged path: resolve the conflict, then run again")
	case 'R', 'C':
		if len(fields) < 2 {
			return "", nil, fmt.Errorf("git printed a truncated rename: %q", out)
		}
		fields = fields[1:]
	}
	return string(fields[0]), fields[1:], nil
}
