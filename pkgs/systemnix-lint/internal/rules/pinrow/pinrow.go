// Package pinrow holds the pin-row-replacement rule of systemnix-lint: a
// staged rewrite of a lib/flake-input-pin-audit.nix allowlist row whose
// input was itself committed to the file within the last 24 hours warns
// that a concurrent session may be overwriting that row. It ports
// scripts/audit-pin-row-replacement.sh, the gate born of the 2026-11-14/15
// cv-row failure: two sessions swapped the same allowlist row hours apart,
// each without seeing the other's evidence. The eval-time audit cannot see
// edit timing (sandboxed, no git), so the guard lives in git.
//
// The rule reads only the staged diff of lib/flake-input-pin-audit.nix and
// that file's own history, with the environment the process inherited, so
// that a commit hook judges the index being committed (GIT_INDEX_FILE).
//
// WARN-only by design: both sessions may be legitimately progressing the
// same pin (fix upstream, lift, re-float), so the rule never blocks — it
// makes the "someone else edited this row <24h ago" fact loud at the
// moment of overwrite, the only time the second session can still look
// before clobbering. It fails open, as the gate does: when the file is
// not staged, or on any git error, it reports nothing and returns no
// error.
package pinrow

import (
	"fmt"
	"os/exec"
	"regexp"
	"strings"

	"github.com/larsartmann/systemnix/systemnix-lint/internal/finding"
	"github.com/larsartmann/systemnix/systemnix-lint/internal/rule"
)

// The gate's constants, named as the shell script names them.
const (
	// Name is what -rules selects.
	Name = "pin-row-replacement"
	// File is the only file the rule reads: the allowlist of pinned
	// flake inputs, one row of evidence per input.
	File = "lib/flake-input-pin-audit.nix"
	// WindowHours is how far back a prior commit of a row counts as
	// concurrent.
	WindowHours = 24
)

// id names the findings of the rule in every report.
var id = finding.Rule{ID: Name, Name: "pin-audit allowlist row"}

// rowToken matches the gate's `[A-Za-z0-9_.-]+ = "`: an allowlist row's
// input name with its assignment, up to the opening quote of the reason.
var rowToken = regexp.MustCompile(`[A-Za-z0-9_.-]+ = "`)

// rowSuffix is what rowToken matches besides the name; the gate strips
// it with sed.
const rowSuffix = ` = "`

func init() { rule.Register(gate{}) }

// gate is the pin-row-replacement check.
type gate struct{}

var _ rule.Rule = gate{}

func (gate) Name() string { return Name }

func (gate) Describe() string {
	return "a staged rewrite of a lib/flake-input-pin-audit.nix row whose input was committed within the last 24 hours"
}

// Run picks the allowlist rows the staged diff of the pin-audit file
// touches and pickaxes the file's history for prior commits of each row
// inside the 24h window. Every prior commit is one warning that names
// the row and that commit: a concurrent session may be overwriting the
// row.
//
// The rule fails open, as the gate does: when the file is not staged, or
// git fails (not installed included), there is nothing to pickaxe, so it
// reports nothing and returns no error. Its findings are warnings by
// design and never fail the run.
func (gate) Run(ctx rule.Context) ([]finding.Finding, error) {
	var found []finding.Finding
	for _, name := range stagedNames(ctx.Root) {
		for _, commit := range priorCommits(ctx.Root, name) {
			f := finding.New(finding.Warn, id, File, 0, 0,
				fmt.Sprintf("allowlist row '%s' is being replaced within %dh of commit %s (%s) — concurrent sessions may be overwriting each other's pin evidence (the 2026-11-14 cv-row class).",
					name, WindowHours, commit.short, commit.date),
				"Verify the prior session's evidence before overwriting the row.")
			// The finding comes out of the staged diff itself, so the
			// commit owes it whether or not the list of staged paths of
			// the run names the file.
			f.InDiff = ctx.Staged
			found = append(found, f)
		}
	}
	return found, nil
}

// prior is one commit the pickaxe found: its short hash and committer
// date, the gate's %h|%cI.
type prior struct {
	short string
	date  string
}

// stagedNames runs the gate's two git commands in the checkout at root
// and returns the input name of every allowlist row line the staged diff
// touches, in diff order and once per line — a rewritten row stands on a
// removed and an added line and is pickaxed twice, as the gate does.
// When the file is not staged, or git fails, it returns nil.
func stagedNames(root string) []string {
	staged, err := exec.Command("git", "-C", root, "diff", "--cached", "--name-only", "--", File).Output()
	if err != nil || len(strings.TrimSpace(string(staged))) == 0 {
		return nil
	}
	diff, err := exec.Command("git", "-C", root, "diff", "--cached", "--", File).Output()
	if err != nil {
		return nil
	}
	var names []string
	for line := range strings.Lines(string(diff)) {
		if !touchedLine(line) {
			continue
		}
		for _, token := range rowToken.FindAllString(line, -1) {
			names = append(names, strings.TrimSuffix(token, rowSuffix))
		}
	}
	return names
}

// touchedLine says whether a diff line adds or removes content, the
// gate's `^[+-][^+-]`: the second character must be there and must not
// be a + or -, so no file header (`---`, `+++`) matches.
func touchedLine(line string) bool {
	if len(line) < 2 {
		return false
	}
	if line[0] != '+' && line[0] != '-' {
		return false
	}
	return line[1] != '+' && line[1] != '-'
}

// priorCommits pickaxes the history of the file at root for commits
// inside the 24h window whose patch touches the row of name, the gate's
// `git log -G"<name> = " --since="24 hours ago"`. A git failure finds
// nothing, as the gate's `|| true` does.
func priorCommits(root, name string) []prior {
	out, err := exec.Command("git", "-C", root, "log",
		"-G"+name+" = ",
		fmt.Sprintf("--since=%d hours ago", WindowHours),
		"--format=%h|%cI",
		"--", File,
	).Output()
	if err != nil {
		return nil
	}
	var commits []prior
	for entry := range strings.Lines(string(out)) {
		entry = strings.TrimSpace(entry)
		if entry == "" {
			continue
		}
		short, date, _ := strings.Cut(entry, "|")
		commits = append(commits, prior{short: short, date: date})
	}
	return commits
}
