// Package config loads the repository's linter configuration. It is JSON
// in which `//` and `/* */` comments are allowed, because every rule the
// configuration states needs to say next to itself why it is safe.
package config

import (
	"bytes"
	"encoding/json"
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
	problems = appendPatterns(problems, c.ScriptGlobs, "bad scriptGlobs pattern")
	problems = appendPatterns(problems, c.Exclude, "bad exclude pattern")
	for _, h := range c.FixHints {
		if h.Glob == "" || h.Hint == "" {
			problems = append(problems, "fixHints: every entry needs a \"glob\" and a \"hint\"")
			continue
		}
		problems = appendPatterns(problems, []string{h.Glob}, fmt.Sprintf("fixHints %s: bad glob", h.Glob))
	}
	for _, e := range c.Entrypoints {
		if e == "" {
			problems = append(problems, `entrypoints: an entry is empty`)
		}
	}
	if len(problems) == 0 {
		return nil
	}
	return fmt.Errorf("%s", strings.Join(problems, "\n"))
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
	var out bytes.Buffer
	inString := false
	for i := 0; i < len(src); i++ {
		c := src[i]
		switch {
		case inString && c == '\\':
			out.WriteByte(c)
			if i+1 < len(src) {
				i++
				out.WriteByte(src[i])
			}
		case c == '"':
			inString = !inString
			out.WriteByte(c)
		case !inString && c == '/' && i+1 < len(src) && src[i+1] == '/':
			for i < len(src) && src[i] != '\n' {
				i++
			}
			out.WriteByte('\n')
		case !inString && c == '/' && i+1 < len(src) && src[i+1] == '*':
			i += 2
			for i+1 < len(src) && (src[i] != '*' || src[i+1] != '/') {
				if src[i] == '\n' {
					out.WriteByte('\n')
				}
				i++
			}
			i++
		default:
			out.WriteByte(c)
		}
	}
	return out.Bytes()
}
