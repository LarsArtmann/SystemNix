// Command systemnix-lint runs the rules of the SystemNix repository from
// one binary, so that nix flake check, the pre-commit hook and CI judge
// the same way.
//
// Exit codes: 0 clean (with -staged: nothing the commit owes), 1 at
// least one FAIL finding, 2 usage or internal error (an unknown rule,
// -staged outside a git checkout, a report that could not be written).
package main

import (
	"errors"
	"flag"
	"fmt"
	"io"
	"maps"
	"os"
	"path/filepath"
	"slices"
	"strings"

	"github.com/larsartmann/systemnix/systemnix-lint/internal/finding"
	"github.com/larsartmann/systemnix/systemnix-lint/internal/rule"
	_ "github.com/larsartmann/systemnix/systemnix-lint/internal/rules/all"
	"github.com/larsartmann/systemnix/systemnix-lint/internal/selftest"
)

// options is what the flags say.
type options struct {
	root     string
	staged   bool
	rules    string
	selftest bool
	version  bool
}

func main() {
	os.Exit(run(os.Args[1:], os.Stdout, os.Stderr))
}

func run(args []string, stdout, stderr io.Writer) int {
	return execute(args, stdout, stderr, rule.All())
}

// execute is the command, with the registered rules given so that a
// test can hand in its own.
func execute(args []string, stdout, stderr io.Writer, registered []rule.Rule) int {
	opts, err := parse(args, stderr)
	switch {
	case errors.Is(err, flag.ErrHelp):
		return finding.ExitClean
	case err != nil:
		return fail(stderr, finding.ToolName+": "+err.Error()+"\n")
	}
	switch {
	case opts.version:
		return emit(stdout, finding.ToolName+" "+finding.Version+"\n")
	case opts.selftest:
		return selftest.Run(stdout)
	}
	return lint(stdout, stderr, opts, registered)
}

func parse(args []string, stderr io.Writer) (options, error) {
	var opts options
	flags := flag.NewFlagSet(finding.ToolName, flag.ContinueOnError)
	flags.SetOutput(stderr)
	flags.StringVar(&opts.root, "root", "",
		"repository root (default: the git checkout of the working directory, else the working directory)")
	flags.BoolVar(&opts.staged, "staged", false,
		"judge the commit in the git index: only a finding the commit can have caused fails the run")
	flags.StringVar(&opts.rules, "rules", "",
		"comma-separated names of the rules to run (default: every registered rule)")
	flags.BoolVar(&opts.selftest, "selftest", false,
		"prove the exit contract on rules written for the proof, then exit 0 or 1")
	flags.BoolVar(&opts.version, "version", false, "print the version")
	if err := flags.Parse(args); err != nil {
		return opts, err
	}
	if flags.NArg() > 0 {
		return opts, fmt.Errorf("unexpected argument %q", flags.Arg(0))
	}
	return opts, nil
}

// lint runs the selected rules below the root, writes the report and
// returns the exit code.
func lint(stdout, stderr io.Writer, opts options, registered []rule.Rule) int {
	ctx, err := locate(opts)
	if err != nil {
		return fail(stderr, finding.ToolName+": "+err.Error()+"\n")
	}
	rules, err := selectRules(opts.rules, registered)
	if err != nil {
		return fail(stderr, finding.ToolName+": "+err.Error()+"\n")
	}
	report, err := rule.Run(ctx, rules)
	code := finding.ExitCode(report, err)
	if code == finding.ExitError {
		return fail(stderr, finding.ToolName+": "+err.Error()+"\n")
	}
	if err := report.Render(stdout); err != nil {
		return fail(stderr, finding.ToolName+": "+err.Error()+"\n")
	}
	return code
}

// locate resolves the root and, in the staged scope, the paths of the
// commit in the git index.
func locate(opts options) (rule.Context, error) {
	root, err := rootOf(opts.root)
	if err != nil {
		return rule.Context{}, err
	}
	ctx := rule.Context{Root: root}
	if !opts.staged {
		return ctx, nil
	}
	if ctx.StagedPaths, err = rule.StagedPaths(root); err != nil {
		return rule.Context{}, err
	}
	ctx.Staged = true
	return ctx, nil
}

// rootOf resolves the root: the one given, else the git checkout of the
// working directory, else the working directory itself.
func rootOf(root string) (string, error) {
	if root == "" {
		if top, err := rule.Toplevel("."); err == nil {
			root = top
		} else if root, err = os.Getwd(); err != nil {
			return "", err
		}
	}
	root, err := filepath.Abs(root)
	if err != nil {
		return "", err
	}
	info, err := os.Stat(root)
	if err != nil {
		return "", err
	}
	if !info.IsDir() {
		return "", fmt.Errorf("root %s is not a directory", root)
	}
	return root, nil
}

// selectRules returns the rules that the -rules flag names, in the
// order of the registry. An empty flag selects every registered rule.
func selectRules(spec string, registered []rule.Rule) ([]rule.Rule, error) {
	if spec == "" {
		return registered, nil
	}
	wanted := map[string]bool{}
	for _, name := range strings.Split(spec, ",") {
		if name = strings.TrimSpace(name); name == "" {
			return nil, fmt.Errorf("-rules %q has an empty name", spec)
		}
		wanted[name] = true
	}
	var rules []rule.Rule
	for _, r := range registered {
		if wanted[r.Name()] {
			rules = append(rules, r)
			delete(wanted, r.Name())
		}
	}
	if len(wanted) > 0 {
		return nil, fmt.Errorf("unknown rule %q%s", slices.Sorted(maps.Keys(wanted))[0], known(registered))
	}
	return rules, nil
}

// known lists the registered names, so that a typo shows what exists.
func known(registered []rule.Rule) string {
	if len(registered) == 0 {
		return ": no rule is registered"
	}
	names := make([]string, len(registered))
	for i, r := range registered {
		names[i] = r.Name()
	}
	return " (registered: " + strings.Join(names, ", ") + ")"
}

// emit writes text and turns a failed write into an error exit: a report
// that never reached the reader must not look like a pass.
func emit(w io.Writer, text string) int {
	if _, err := io.WriteString(w, text); err != nil {
		return finding.ExitError
	}
	return finding.ExitClean
}

// fail writes an error message and returns the no-verdict code whatever
// the write does.
func fail(w io.Writer, text string) int {
	_, _ = io.WriteString(w, text)
	return finding.ExitError
}
