// Command nix-import-lint fails when a .nix file of a repository is used
// by nothing and does not say why.
//
// Exit codes: 0 no finding, 1 at least one finding, 2 the run could not
// produce a verdict (bad configuration, unreadable file, missing git).
package main

import (
	"flag"
	"fmt"
	"io"
	"os"
	"path/filepath"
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
	version         bool
}

func main() {
	os.Exit(run(os.Args[1:], os.Stdout, os.Stderr))
}

func run(args []string, stdout, stderr io.Writer) int {
	var opts options
	flags := flag.NewFlagSet("nix-import-lint", flag.ContinueOnError)
	flags.SetOutput(stderr)
	flags.StringVar(&opts.root, "root", "", "repository root (default: the nearest ancestor of the working directory that holds "+config.FileName+")")
	flags.StringVar(&opts.configPath, "config", "", "configuration file (default: <root>/"+config.FileName+")")
	flags.StringVar(&opts.format, "format", "text", "output format: text or json")
	flags.StringVar(&opts.explain, "explain", "", "print why PATH is used or unused, then exit")
	flags.BoolVar(&opts.listIntentional, "list-intentional", false, "print the register of intentional orphans, then exit")
	flags.BoolVar(&opts.version, "version", false, "print the version")
	if err := flags.Parse(args); err != nil {
		return exitError
	}
	if opts.version {
		fmt.Fprintln(stdout, "nix-import-lint", finding.Version)
		return exitClean
	}
	if opts.format != "text" && opts.format != "json" {
		fmt.Fprintf(stderr, "nix-import-lint: unknown -format %q (text or json)\n", opts.format)
		return exitError
	}
	result, code := analyse(opts, stderr)
	if result == nil {
		return code
	}
	switch {
	case opts.explain != "":
		return explain(stdout, stderr, result, opts.explain)
	case opts.listIntentional:
		return listIntentional(stdout, result)
	}
	return report(stdout, stderr, result, opts.format)
}

func analyse(opts options, stderr io.Writer) (*lint.Result, int) {
	root, cfgPath, err := locate(opts)
	if err != nil {
		fmt.Fprintf(stderr, "nix-import-lint: %v\n", err)
		return nil, exitError
	}
	cfg, err := config.Load(cfgPath)
	if err != nil {
		fmt.Fprintf(stderr, "nix-import-lint: %v\n", err)
		return nil, exitError
	}
	result, err := lint.Run(lint.Options{Root: root, Config: cfg, ConfigName: filepath.Base(cfgPath), Now: time.Now()})
	if err != nil {
		fmt.Fprintf(stderr, "nix-import-lint: %v\n", err)
		return nil, exitError
	}
	return result, exitClean
}

// locate resolves the repository root and the configuration file.
func locate(opts options) (root, cfgPath string, err error) {
	root = opts.root
	if root == "" {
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
			return "", fmt.Errorf("no %s found in the working directory or any ancestor: run from the repository, or pass -root", config.FileName)
		}
		dir = parent
	}
}

func report(stdout, stderr io.Writer, result *lint.Result, format string) int {
	if format == "json" {
		if err := finding.WriteJSON(stdout, result.Report); err != nil {
			fmt.Fprintf(stderr, "nix-import-lint: %v\n", err)
			return exitError
		}
	} else if err := finding.WriteText(stdout, result.Report); err != nil {
		fmt.Fprintf(stderr, "nix-import-lint: %v\n", err)
		return exitError
	}
	if result.Report.OK {
		return exitClean
	}
	return exitFindings
}

func explain(stdout, stderr io.Writer, result *lint.Result, path string) int {
	lines, err := result.Explain(filepath.ToSlash(path))
	if err != nil {
		fmt.Fprintf(stderr, "nix-import-lint: %v\n", err)
		return exitError
	}
	for _, line := range lines {
		fmt.Fprintln(stdout, line)
	}
	return exitClean
}

func listIntentional(stdout io.Writer, result *lint.Result) int {
	if len(result.Report.Intentional) == 0 {
		fmt.Fprintln(stdout, "no intentional orphans")
		return exitClean
	}
	for _, o := range result.Report.Intentional {
		until := ""
		if o.Until != "" {
			until = "  until " + o.Until
		}
		fmt.Fprintf(stdout, "%s  since %s%s\n  reason: %s\n  lift: %s\n", o.Path, o.Since, until, o.Reason, o.Lift)
	}
	return exitClean
}
