// Package todobulk holds the todo-bulk rule of systemnix-lint: a staged
// diff of the queue that adds more than 50 open rows in one commit fails
// the run. It ports scripts/check-todo-bulk.sh, the gate that stops the
// next bulk harvest at the hook: one such commit added 1,538 open rows
// to TODO_LIST.md on 2026-11-07, and 42 % of the open queue was still
// that day's harvest on 2026-11-26.
//
// Only TODO_LIST.md is read, and only the commit in the git index. The
// rule runs the gate's own git command with the environment the process
// inherited, so that a commit hook judges the index being committed
// (GIT_INDEX_FILE) and not the tree.
package todobulk

import (
	"fmt"
	"os"
	"os/exec"
	"strings"

	"github.com/larsartmann/systemnix/systemnix-lint/internal/finding"
	"github.com/larsartmann/systemnix/systemnix-lint/internal/rule"
)

// The gate's constants, named as the shell script names them.
const (
	// Name is what -rules selects.
	Name = "todo-bulk"
	// Queue is the only file the rule reads: the libraries are not a
	// dispatch surface.
	Queue = "TODO_LIST.md"
	// Limit is how many open rows one commit may add.
	Limit = 50
	// Override is the owner's variable: anything non-empty lets a
	// harvest through and says so. Agents do not set it.
	Override = "TODO_BULK_HARVEST_OK"
)

// id names the findings of the rule in every report.
var id = finding.Rule{ID: Name, Name: "queue harvest"}

// addedOpenRow is the start of an added line of the diff that is an open
// row, the gate's `^+- \[ \] `. A ticked row (`+- [x] `) and a removed
// line (`-- [ ] `) do not start with it, and no header of a diff does.
const addedOpenRow = "+- [ ] "

func init() { rule.Register(bulk{}) }

// bulk is the todo-bulk check.
type bulk struct{}

var _ rule.Rule = bulk{}

func (bulk) Name() string { return Name }

func (bulk) Describe() string {
	return "a staged diff of TODO_LIST.md that adds more than 50 open rows in one commit"
}

// Run counts the open rows the staged commit adds to the queue. Above
// the limit it reports one finding that names the count and the limit.
// Under the owner's override that finding is a warning: the run passes
// and the report still says what was allowed.
//
// The rule fails open, as the gate does: without git, outside a checkout
// or on any git error there is nothing to count, so it reports nothing
// and returns no error. A run that cannot see the index passes this rule
// rather than ending without a verdict.
func (bulk) Run(ctx rule.Context) ([]finding.Finding, error) {
	count, err := stagedOpenAdditions(ctx.Root)
	if err != nil || count <= Limit {
		return nil, nil
	}
	severity, fix := finding.Fail, fmt.Sprintf("Split the work, or let the owner set %s=1 for this commit.", Override)
	message := fmt.Sprintf("%d staged open rows in %s exceed the limit of %d in one commit.", count, Queue, Limit)
	if os.Getenv(Override) != "" {
		severity, fix = finding.Warn, "Nothing to fix: the owner allowed this harvest for this commit."
		message = fmt.Sprintf("%d staged open rows in %s exceed the limit of %d, allowed by %s.", count, Queue, Limit, Override)
	}
	f := finding.New(severity, id, Queue, 0, 0, message, fix)
	// The finding comes out of the staged diff itself, so the commit owes
	// it whether or not the list of staged paths of the run names the
	// queue.
	f.InDiff = ctx.Staged
	return []finding.Finding{f}, nil
}

// stagedOpenAdditions runs the gate's git command in the checkout at
// root and counts the open rows its output adds. Ticked rows and removed
// lines never count, so removed rows never offset added ones. Any
// failure, git not installed included, is returned and nothing is
// counted.
func stagedOpenAdditions(root string) (int, error) {
	out, err := exec.Command("git", "-C", root, "diff", "--cached", "-U0", "--", Queue).Output()
	if err != nil {
		return 0, err
	}
	count := 0
	for line := range strings.Lines(string(out)) {
		if strings.HasPrefix(line, addedOpenRow) {
			count++
		}
	}
	return count, nil
}
