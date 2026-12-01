// Package config loads the repository's linter configuration. It is JSON
// in which `//` and `/* */` comments are allowed, because every rule the
// configuration states needs to say next to itself why it is safe.
package config

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"strings"

	"github.com/larsartmann/systemnix/nix-import-lint/internal/glob"
)

// FileName is the configuration's default name at the repository root.
const FileName = ".nix-import-lint.json"

// Discovery declares a directory whose .nix files are imported at run time
// by a readDir-and-filter loop, which no static reading can follow.
type Discovery struct {
	// Dir is the directory, repository-relative.
	Dir string `json:"dir"`
	// Exclude lists filename patterns the loop skips, such as "_*.nix".
	Exclude []string `json:"exclude,omitempty"`
	// DeclaredIn is the .nix file that performs the discovery. The linter
	// checks that this file still names the directory and still calls
	// readDir or listFilesRecursive: a rule left behind by a refactor
	// would mark every file of the directory imported.
	DeclaredIn string `json:"declaredIn"`
}

// FixHint is the repair instruction for orphans below a path.
type FixHint struct {
	Glob string `json:"glob"`
	Hint string `json:"hint"`
}

// Config is the whole configuration file.
type Config struct {
	// Entrypoints are the files everything must be reachable from.
	Entrypoints []string `json:"entrypoints"`
	// Discovery holds the run-time discovery rules.
	Discovery []Discovery `json:"discovery"`
	// ScriptGlobs match the non-Nix files that may name .nix files: a
	// script that evaluates or copies a file is a legitimate consumer.
	ScriptGlobs []string `json:"scriptGlobs"`
	// Exclude matches .nix paths the linter never looks at.
	Exclude []string `json:"exclude"`
	// RootAliases are the expressions that evaluate to the repository
	// root inside strings, such as root or inputs.self.
	RootAliases []string `json:"rootAliases"`
	// FixHints give orphans below a path their repair instruction.
	FixHints []FixHint `json:"fixHints"`
}

var defaultAliases = []string{"root", "self", "inputs.self"}

// Load reads the configuration file and fills in the defaults.
func Load(path string) (Config, error) {
	raw, err := os.ReadFile(path)
	if err != nil {
		return Config{}, err
	}
	var cfg Config
	decoder := json.NewDecoder(bytes.NewReader(stripComments(raw)))
	// An unknown key is a typo that would configure nothing, so it is an
	// error rather than a silent default.
	decoder.DisallowUnknownFields()
	if err := decoder.Decode(&cfg); err != nil {
		return Config{}, fmt.Errorf("%s: not a valid configuration: %v", path, err)
	}
	if len(cfg.Entrypoints) == 0 {
		cfg.Entrypoints = []string{"flake.nix"}
	}
	if len(cfg.RootAliases) == 0 {
		cfg.RootAliases = defaultAliases
	}
	if err := cfg.Validate(); err != nil {
		return Config{}, fmt.Errorf("%s: %w", path, err)
	}
	return cfg, nil
}

// Validate reports every defect, one per line.
func (c Config) Validate() error {
	problems := c.discoveryProblems()
	problems = appendPatterns(problems, c.ScriptGlobs, "bad scriptGlobs pattern")
	problems = appendPatterns(problems, c.Exclude, "bad exclude pattern")
	problems = c.hintProblems(problems)
	problems = c.entrypointProblems(problems)
	if len(problems) == 0 {
		return nil
	}
	return errors.New(strings.Join(problems, "\n"))
}

// discoveryProblems validates the discovery rules, one problem per rule.
func (c Config) discoveryProblems() []string {
	var problems []string
	for _, d := range c.Discovery {
		switch {
		case d.Dir == "":
			problems = append(problems, `discovery: a rule has no "dir"`)
		case d.DeclaredIn == "":
			problems = append(problems, fmt.Sprintf("discovery %s: no \"declaredIn\"", d.Dir))
		case !strings.HasSuffix(d.DeclaredIn, ".nix"):
			problems = append(problems, fmt.Sprintf("discovery %s: \"declaredIn\" %q is not a .nix file", d.Dir, d.DeclaredIn))
		}
		problems = appendPatterns(problems, d.Exclude, fmt.Sprintf("discovery %s: bad exclude pattern", d.Dir))
	}
	return problems
}

func (c Config) hintProblems(problems []string) []string {
	for _, h := range c.FixHints {
		if h.Glob == "" || h.Hint == "" {
			problems = append(problems, "fixHints: every entry needs a \"glob\" and a \"hint\"")
			continue
		}
		problems = appendPatterns(problems, []string{h.Glob}, fmt.Sprintf("fixHints %s: bad glob", h.Glob))
	}
	return problems
}

func (c Config) entrypointProblems(problems []string) []string {
	for _, e := range c.Entrypoints {
		if e == "" {
			problems = append(problems, `entrypoints: an entry is empty`)
		}
	}
	return problems
}

// Hint returns the repair instruction for path, or the generic one.
func (c Config) Hint(path string) string {
	for _, h := range c.FixHints {
		if m, err := glob.Compile(h.Glob); err == nil && m.Match(path) {
			return h.Hint
		}
	}
	return "import it from the file that needs it, delete it"
}

func appendPatterns(problems []string, patterns []string, label string) []string {
	for _, p := range patterns {
		if _, err := glob.Compile(p); err != nil {
			problems = append(problems, fmt.Sprintf("%s %q: %v", label, p, err))
		}
	}
	return problems
}

// stripComments removes `//` and `/* */` comments outside strings and
// keeps every newline so error positions stay right.
func stripComments(src []byte) []byte {
	s := &stripper{src: src}
	for s.at < len(src) {
		switch c := src[s.at]; {
		case s.inString && c == '\\':
			s.escaped()
		case c == '"':
			s.inString = !s.inString
			s.out.WriteByte(c)
		case !s.inString && c == '/' && s.followedBy('/'):
			s.lineToEnd()
		case !s.inString && c == '/' && s.followedBy('*'):
			s.block()
		default:
			s.out.WriteByte(c)
		}
		s.at++
	}
	return s.out.Bytes()
}

// stripper is the state of one pass of stripComments.
type stripper struct {
	src      []byte
	out      bytes.Buffer
	at       int
	inString bool
}

// followedBy says whether the byte after the current one is c.
func (s *stripper) followedBy(c byte) bool {
	return s.at+1 < len(s.src) && s.src[s.at+1] == c
}

// escaped copies a backslash and the byte it escapes.
func (s *stripper) escaped() {
	s.out.WriteByte(s.src[s.at])
	if s.at+1 < len(s.src) {
		s.at++
		s.out.WriteByte(s.src[s.at])
	}
}

// lineToEnd drops a `//` comment up to its newline, which it keeps.
func (s *stripper) lineToEnd() {
	for s.at < len(s.src) && s.src[s.at] != '\n' {
		s.at++
	}
	s.out.WriteByte('\n')
}

// block drops a `/* */` comment and keeps every newline inside it.
func (s *stripper) block() {
	s.at += 2
	for s.at+1 < len(s.src) && (s.src[s.at] != '*' || s.src[s.at+1] != '/') {
		if s.src[s.at] == '\n' {
			s.out.WriteByte('\n')
		}
		s.at++
	}
	s.at++
}
