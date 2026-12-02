// Command nix-import-lint fails when a .nix file of a repository is used
// by nothing and does not say why.
//
// Exit codes: 0 no finding (with -staged: none the commit owes), 1 at
// least one finding, 2 the run could not produce a verdict (bad
// configuration, unreadable file, missing git).
package main

import (
	"errors"
	"flag"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"
	"time"

	"github.com/larsartmann/systemnix/nix-import-lint/internal/config"
	"github.com/larsartmann/systemnix/nix-import-lint/internal/finding"
	"github.com/larsartmann/systemnix/nix-import-lint/internal/lint"
)

const (
	exitClean    = 0
	exitFindings = 1
	exitError    = 2
)

type options struct {
	root            string
	configPath      string
	format          string
	explain         string
	listIntentional bool
	census          bool
	staged          bool
	version         bool
}

func main() {
	os.Exit(run(os.Args[1:], os.Stdout, os.Stderr))
}

func run(args []string, stdout, stderr io.Writer) int {
	opts, err := parse(args, stderr)
	switch {
	case errors.Is(err, flag.ErrHelp):
		return exitClean
	case err != nil:
		return fail(stderr, "nix-import-lint: "+err.Error()+"\n")
	}
	if opts.version {
		return emit(stdout, "nix-import-lint "+finding.Version+"\n")
	}
	result, err := analyse(opts)
	if err != nil {
		return fail(stderr, "nix-import-lint: "+err.Error()+"\n")
	}
	listing, err := listing(result, opts)
	if err != nil {
		return fail(stderr, "nix-import-lint: "+err.Error()+"\n")
	}
	if listing != "" {
		return emit(stdout, listing)
	}
	return report(stdout, stderr, result, opts.format)
}

func parse(args []string, stderr io.Writer) (options, error) {
	var opts options
	flags := flag.NewFlagSet("nix-import-lint", flag.ContinueOnError)
	flags.SetOutput(stderr)
	flags.StringVar(&opts.root, "root", "", "repository root (default: the nearest ancestor of the working directory that holds "+config.FileName+")")
	flags.StringVar(&opts.configPath, "config", "", "configuration file (default: <root>/"+config.FileName+")")
	flags.StringVar(&opts.format, "format", "text", "output format of the report: text or json")
	flags.StringVar(&opts.explain, "explain", "", "print why PATH is used or unused, then exit")
	flags.BoolVar(&opts.listIntentional, "list-intentional", false, "print the register of intentional orphans, then exit")
	flags.BoolVar(&opts.census, "census", false, "print every .nix file with the source of each reference to it, then exit")
	flags.BoolVar(&opts.staged, "staged", false, "judge the commit in the git index: only a finding the commit can have caused fails the run")
	flags.BoolVar(&opts.version, "version", false, "print the version")
	if err := flags.Parse(args); err != nil {
		return opts, err
	}
	if opts.format != "text" && opts.format != "json" {
		return opts, fmt.Errorf("unknown -format %q (text or json)", opts.format)
	}
	if flags.NArg() > 0 {
		return opts, fmt.Errorf("unexpected argument %q: paths are given with -explain", flags.Arg(0))
	}
	return opts, nil
}

func analyse(opts options) (*lint.Result, error) {
	root, cfgPath, err := locate(opts)
	if err != nil {
		return nil, err
	}
	cfg, err := config.Load(cfgPath)
	if err != nil {
		return nil, err
	}
	return lint.Run(lint.Options{Root: root, Config: cfg, ConfigName: filepath.Base(cfgPath), Now: time.Now(), Staged: opts.staged})
}

// locate resolves the repository root and the configuration file.
func locate(opts options) (root, cfgPath string, err error) {
	if root = opts.root; root == "" {
		if root, err = findRoot(); err != nil {
			return "", "", err
		}
	}
	if root, err = filepath.Abs(root); err != nil {
		return "", "", err
	}
	cfgPath = opts.configPath
	if cfgPath == "" {
		cfgPath = filepath.Join(root, config.FileName)
	}
	return root, cfgPath, nil
}

// findRoot walks up from the working directory to the first directory
// that holds the configuration file.
func findRoot() (string, error) {
	dir, err := os.Getwd()
	if err != nil {
		return "", err
	}
	for {
		if _, err := os.Stat(filepath.Join(dir, config.FileName)); err == nil {
			return dir, nil
		}
		parent := filepath.Dir(dir)
		if parent == dir {
			return "", fmt.Errorf("no %s in the working directory or any ancestor: run from the repository, or pass -root", config.FileName)
		}
		dir = parent
	}
}

// listing returns the text of an informational mode, or "" when the
// report is wanted.
func listing(result *lint.Result, opts options) (string, error) {
	switch {
	case opts.explain != "":
		lines, err := result.Explain(filepath.ToSlash(opts.explain))
		if err != nil {
			return "", err
		}
		return strings.Join(lines, "\n") + "\n", nil
	case opts.listIntentional:
		return register(result), nil
	case opts.census:
		return census(result), nil
	}
	return "", nil
}

func report(stdout, stderr io.Writer, result *lint.Result, format string) int {
	var err error
	if format == "json" {
		err = finding.WriteJSON(stdout, result.Report)
	} else {
		err = finding.WriteText(stdout, result.Report)
	}
	if err != nil {
		return fail(stderr, "nix-import-lint: "+err.Error()+"\n")
	}
	if result.Report.OK {
		return exitClean
	}
	return exitFindings
}

func register(result *lint.Result) string {
	if len(result.Report.Intentional) == 0 {
		return "no intentional orphans\n"
	}
	lines := make([]string, 0, 3*len(result.Report.Intentional))
	for _, o := range result.Report.Intentional {
		until := ""
		if o.Until != "" {
			until = "  until " + o.Until
		}
		lines = append(lines,
			fmt.Sprintf("%s  since %s%s", o.Path, o.Since, until),
			"  reason: "+o.Reason,
			"  lift: "+o.Lift)
	}
	return strings.Join(lines, "\n") + "\n"
}

func census(result *lint.Result) string {
	rows := result.Census()
	lines := make([]string, 0, len(rows))
	for _, row := range rows {
		state := "UNUSED"
		if row.Used {
			state = "used"
		}
		lines = append(lines, fmt.Sprintf("%-6s %s  <-  %s", state, row.Path, strings.Join(row.Reasons, " | ")))
	}
	if len(lines) == 0 {
		return ""
	}
	return strings.Join(lines, "\n") + "\n"
}

// emit writes text and turns a failed write into an error exit: a report
// that never reached the reader must not look like a pass.
func emit(w io.Writer, text string) int {
	if _, err := io.WriteString(w, text); err != nil {
		return exitError
	}
	return exitClean
}

// fail writes an error message and exits with the no-verdict code whatever
// the write does.
func fail(w io.Writer, text string) int {
	_, _ = io.WriteString(w, text)
	return exitError
}
