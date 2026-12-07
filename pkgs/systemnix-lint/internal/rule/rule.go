// Package rule holds the registry of the checks of systemnix-lint and
// runs them. A rule registers itself from the init function of its
// package, so the import list of the command decides what the binary can
// check; the command, the pre-commit hook and the nix check all run the
// same registry.
package rule

import (
	"fmt"
	"slices"
	"strings"

	"github.com/larsartmann/systemnix/systemnix-lint/internal/finding"
)

// Context is what a run gives every rule.
type Context struct {
	// Root is the repository root, absolute.
	Root string
	// Staged selects the staged scope: the run judges the commit in the
	// git index, not the tree.
	Staged bool
	// StagedPaths lists the paths the staged commit touches, relative
	// to Root, with forward slashes, sorted. Empty unless Staged.
	StagedPaths []string
}

// Rule is one check. Name is what -rules selects, so it must be unique;
// Describe says in one sentence what the rule finds.
type Rule interface {
	Name() string
	Describe() string
	Run(ctx Context) ([]finding.Finding, error)
}

// registered holds every rule of the process, sorted by name.
var registered registry

// registry is a list of rules sorted by name: a lookup is a binary
// search, and All needs no sort.
type registry struct {
	rules []Rule
}

// Register adds a rule to the registry. Call it from an init function.
// It panics on an empty name and on a duplicate name: under one name,
// -rules would select either rule.
func Register(r Rule) { registered.add(r) }

// All returns every registered rule, sorted by name.
func All() []Rule { return slices.Clone(registered.rules) }

// ByName returns the rule called name.
func ByName(name string) (Rule, bool) { return registered.byName(name) }

func (reg *registry) add(r Rule) {
	name := r.Name()
	if name == "" {
		panic("rule.Register: a rule needs a name")
	}
	at, found := slices.BinarySearchFunc(reg.rules, name, byName)
	if found {
		panic("rule.Register: two rules are named " + name)
	}
	reg.rules = slices.Insert(reg.rules, at, r)
}

func (reg *registry) byName(name string) (Rule, bool) {
	at, found := slices.BinarySearchFunc(reg.rules, name, byName)
	if !found {
		return nil, false
	}
	return reg.rules[at], true
}

// byName compares a rule with a name, as the binary search needs it.
func byName(r Rule, name string) int { return strings.Compare(r.Name(), name) }

// Run runs the rules in the order given and merges what they found into
// one report. It is the one way to run rules: the command and the
// selftest both call it, so both decide the exit code the same way.
//
// A rule that cannot run ends the run with its error: a verdict over the
// other rules would rest on an unknown.
func Run(ctx Context, rules []Rule) (finding.Report, error) {
	var all []finding.Finding
	for _, r := range rules {
		found, err := r.Run(ctx)
		if err != nil {
			return finding.Report{}, fmt.Errorf("rule %s: %w", r.Name(), err)
		}
		all = append(all, found...)
	}
	scope := finding.ScopeTree
	if ctx.Staged {
		scope = finding.ScopeStaged
		markStaged(all, ctx.StagedPaths)
	}
	return finding.NewReport(scope, len(rules), all), nil
}

// markStaged marks every finding whose file the commit changes as part
// of the diff. A finding the commit causes another way, such as a
// removed path or a reference to an untracked file, is marked by its
// rule.
func markStaged(findings []finding.Finding, staged []string) {
	for i := range findings {
		if slices.Contains(staged, findings[i].Path) {
			findings[i].InDiff = true
		}
	}
}
