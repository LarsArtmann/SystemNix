// Package glob matches repository-relative slash paths against the small
// pattern language the configuration uses: `*` stays inside one segment,
// a `**` segment matches any number of segments, `?` and `[...]` behave as
// in path.Match.
package glob

import "path"

// Matcher is a compiled pattern.
type Matcher struct {
	segments []string
}

// Compile validates pattern and returns its matcher.
func Compile(pattern string) (Matcher, error) {
	m := Matcher{segments: split(pattern)}
	for _, seg := range m.segments {
		if seg == "**" {
			continue
		}
		if _, err := path.Match(seg, "x"); err != nil {
			return Matcher{}, err
		}
	}
	return m, nil
}

// Match reports whether name matches. name is slash-separated and has no
// leading "./" or "/".
func (m Matcher) Match(name string) bool { return matchSegments(m.segments, split(name)) }

// MatchAny reports whether name matches one of the patterns. An empty list
// matches nothing.
func MatchAny(patterns []string, name string) (bool, error) {
	for _, p := range patterns {
		m, err := Compile(p)
		if err != nil {
			return false, err
		}
		if m.Match(name) {
			return true, nil
		}
	}
	return false, nil
}

func split(s string) []string {
	var out []string
	start := 0
	for i := 0; i <= len(s); i++ {
		if i == len(s) || s[i] == '/' {
			if i > start {
				out = append(out, s[start:i])
			}
			start = i + 1
		}
	}
	return out
}

func matchSegments(pattern, name []string) bool {
	if len(pattern) == 0 {
		return len(name) == 0
	}
	if pattern[0] == "**" {
		return matchSegments(pattern[1:], name) || (len(name) > 0 && matchSegments(pattern, name[1:]))
	}
	if len(name) == 0 {
		return false
	}
	ok, err := path.Match(pattern[0], name[0])
	if err != nil || !ok {
		return false
	}
	return matchSegments(pattern[1:], name[1:])
}
