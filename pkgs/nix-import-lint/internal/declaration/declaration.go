// Package declaration reads the intentional-orphan declaration a Nix file
// carries in its comments and judges whether it says enough.
//
// A declaration is a header line followed by field lines, each a `#`
// comment on its own consecutive line:
//
//	# nix-import-lint: intentional-orphan
//	# reason: <what the file is for and why nothing may import it>
//	# lift: <the observable that ends this status>
//	# since: YYYY-MM-DD
//	# until: YYYY-MM-DD   (optional; re-review is forced once it passes)
//
// The linter refuses a silent near-miss: a header spelled differently, an
// unknown field or a one-word reason is reported, never ignored.
package declaration

import (
	"fmt"
	"regexp"
	"slices"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/larsartmann/systemnix/nix-import-lint/internal/nixlex"
)

// Tool is the directive namespace: what a comment must name to be one.
const Tool = "nix-import-lint"

// IntentionalOrphan is the only directive kind.
const IntentionalOrphan = "intentional-orphan"

// Status judges a declaration as a whole.
type Status uint8

const (
	// Valid is complete and in force.
	Valid Status = iota
	// Invalid is malformed or incomplete; Problems says how.
	Invalid
	// Expired is complete but past its `until` date.
	Expired
)

const (
	minReasonRunes = 20
	minLiftRunes   = 10
	dateLayout     = "2006-01-02"
)

// Declaration is one directive block found in one file.
type Declaration struct {
	File   string
	Line   int // header line
	Reason string
	Lift   string
	Since  string
	Until  string
	// Problems lists every defect when Status is Invalid.
	Problems []string
	status   Status
}

var (
	headerPattern  = regexp.MustCompile(`^` + Tool + `:\s*(.*)$`)
	fieldPattern   = regexp.MustCompile(`(?i)^([a-z][a-z-]*):\s*(.*)$`)
	knownFields    = []string{"reason", "lift", "since", "until"}
	placeholders   = []string{"todo", "tbd", "wip", "xxx", "fixme", "n/a", "none", "because", "reason", "see above"}
	normalizedTool = strings.ReplaceAll(Tool, "-", "")
)

// Find returns every directive block in the file's comment tokens, in
// source order. now is the date `since` and `until` are judged against.
func Find(file string, toks []nixlex.Token, now time.Time) []Declaration {
	var out []Declaration
	for i, t := range toks {
		if t.Kind != nixlex.KindComment || !t.Line {
			continue
		}
		text := strings.TrimSpace(t.Text)
		if m := headerPattern.FindStringSubmatch(text); m != nil {
			out = append(out, judge(file, t.Start.Line, m[1], fields(toks, i), now))
			continue
		}
		if nearMiss(text) {
			out = append(out, Declaration{
				File:     file,
				Line:     t.Start.Line,
				Problems: []string{fmt.Sprintf("malformed directive %q: expected `# %s: %s`", text, Tool, IntentionalOrphan)},
				status:   Invalid,
			})
		}
	}
	return out
}

// Status classifies the declaration as judged on the day it was found.
func (d Declaration) Status() Status { return d.status }

// field is one `key: value` comment line of a declaration.
type field struct{ key, value string }

// fields reads the `key: value` comment lines directly below the header.
// A second header ends the block, and a line shaped like a field is read
// even when its key is unknown, so a misspelling is reported rather than
// silently dropped.
func fields(toks []nixlex.Token, header int) []field {
	var out []field
	line := toks[header].Start.Line
	for _, t := range toks[header+1:] {
		if t.Kind != nixlex.KindComment || !t.Line || t.Start.Line != line+1 {
			return out
		}
		text := strings.TrimSpace(t.Text)
		if headerPattern.MatchString(text) {
			return out
		}
		m := fieldPattern.FindStringSubmatch(text)
		if m == nil {
			return out
		}
		out = append(out, field{key: strings.ToLower(m[1]), value: strings.TrimSpace(m[2])})
		line++
	}
	return out
}

func judge(file string, line int, kind string, fields []field, now time.Time) Declaration {
	d := Declaration{File: file, Line: line}
	var problems []string
	if kind != IntentionalOrphan {
		problems = append(problems, fmt.Sprintf("unknown directive %q: the only directive is `%s`", kind, IntentionalOrphan))
	}
	values, problems := collect(fields, problems)
	d.Reason, problems = require("reason", values["reason"], minReasonRunes, problems)
	d.Lift, problems = require("lift", values["lift"], minLiftRunes, problems)
	d.Since, problems = date("since", values["since"], true, now, problems)
	d.Until, problems = date("until", values["until"], false, now, problems)
	d.Problems = problems
	d.status = classify(d.Until, problems, now)
	return d
}

// collect keeps the value of every well-formed field and reports an
// unknown key or a key given twice.
func collect(fields []field, problems []string) (map[string]string, []string) {
	values := map[string]string{}
	for _, f := range fields {
		switch _, seen := values[f.key]; {
		case !known(f.key):
			problems = append(problems, fmt.Sprintf("unknown field %q (fields: %s)", f.key, strings.Join(knownFields, ", ")))
		case seen:
			problems = append(problems, fmt.Sprintf("field %q is given twice", f.key))
		default:
			values[f.key] = f.value
		}
	}
	return values, problems
}

func classify(until string, problems []string, now time.Time) Status {
	if len(problems) > 0 {
		return Invalid
	}
	if day, err := time.Parse(dateLayout, until); err == nil && now.After(day.AddDate(0, 0, 1)) {
		return Expired
	}
	return Valid
}

func known(key string) bool { return slices.Contains(knownFields, key) }

func require(key, value string, min int, problems []string) (string, []string) {
	switch {
	case value == "":
		problems = append(problems, fmt.Sprintf("field %q is missing", key))
	case placeholder(value):
		problems = append(problems, fmt.Sprintf("field %q is a placeholder (%q), not a %s", key, value, key))
	case utf8.RuneCountInString(value) < min:
		problems = append(problems, fmt.Sprintf("field %q is too short (%d characters, at least %d): say why, not just that", key, utf8.RuneCountInString(value), min))
	}
	return value, problems
}

func date(key, value string, mandatory bool, now time.Time, problems []string) (string, []string) {
	if value == "" {
		if mandatory {
			problems = append(problems, fmt.Sprintf("field %q is missing", key))
		}
		return "", problems
	}
	parsed, err := time.Parse(dateLayout, value)
	if err != nil {
		return value, append(problems, fmt.Sprintf("field %q is %q, expected %s", key, value, dateLayout))
	}
	if key == "since" && parsed.After(now) {
		problems = append(problems, fmt.Sprintf("field %q is %s, which is in the future", key, value))
	}
	return value, problems
}

func placeholder(value string) bool {
	lower := strings.ToLower(strings.TrimSuffix(value, "."))
	for _, p := range placeholders {
		if lower == p {
			return true
		}
	}
	return false
}

// nearMiss says whether a comment is an attempt at a directive: it names
// the tool (in any dash or case spelling) and goes on with a colon or the
// directive kind. Prose that merely mentions the tool is not an attempt.
func nearMiss(text string) bool {
	compact := normalize(text)
	if !strings.HasPrefix(compact, normalizedTool) {
		return false
	}
	rest := compact[len(normalizedTool):]
	return strings.HasPrefix(rest, ":") || strings.HasPrefix(rest, normalize(IntentionalOrphan))
}

func normalize(s string) string {
	compact := strings.ToLower(s)
	for _, c := range []string{"-", "_", " "} {
		compact = strings.ReplaceAll(compact, c, "")
	}
	return compact
}
