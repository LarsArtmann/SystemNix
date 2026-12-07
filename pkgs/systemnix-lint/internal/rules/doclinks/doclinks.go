// Package doclinks holds the doc-links rule of systemnix-lint: a
// relative link in a living doc must resolve, to an existing file or
// directory and, with a #anchor, to a heading of the target markdown
// file. It ports scripts/check-doc-links.sh, the gate that keeps
// README.md, the top-level docs and the agent, service and todo
// libraries free of links that a rename or a rewording broke. The frozen
// snapshots under docs/status/ and docs/planning/ keep their historical
// paths by repo policy and are not read.
//
// The rule reads the working tree, as the gate does: a link is judged
// against the files as they lie below the root, never against the index.
package doclinks

import (
	"errors"
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"syscall"
	"unicode"

	"github.com/larsartmann/systemnix/systemnix-lint/internal/finding"
	"github.com/larsartmann/systemnix/systemnix-lint/internal/rule"
)

// Name is what -rules selects.
const Name = "doc-links"

// id names the findings of the rule in every report.
var id = finding.Rule{ID: Name, Name: "broken link or anchor"}

// The fixes, one per kind of break.
const (
	fixTarget = "Point the link at an existing file or directory, relative to the linking file's directory."
	fixAnchor = "Point the link at a heading of the target by its GitHub slug, or add the heading."
)

// livingDocs is the gate's LIVING_DOCS: the documents whose links must
// resolve. An entry that ends in /*.md takes the markdown files directly
// below its directory. A listed document that does not exist is not
// read: the gate skips it without a message, and so does the rule.
var livingDocs = [...]string{
	"README.md",
	"TODO_LIST.md",
	"FEATURES.md",
	"ROADMAP.md",
	"CHANGELOG.md",
	"AGENTS.md",
	"docs/README.md",
	"docs/CONTRIBUTING.md",
	"docs/gotchas-archive.md",
	"docs/agents/*.md",
	"docs/services/*.md",
	"docs/todo/*.md",
}

// The gate's three patterns. A link is [text](target) with any text and
// a target free of a closing parenthesis; a code span is a backtick, at
// least one other character and a backtick; a heading is at most three
// leading spaces, one to six # and a space or the end of the line after
// them, the gate's [[:space:]] spelled out as C's isspace and nothing
// wider.
var (
	linkRe    = regexp.MustCompile(`\[[^\]]*\]\([^\)]+\)`)
	codeRe    = regexp.MustCompile("`[^`]+`")
	headingRe = regexp.MustCompile(`^[\t\n\v\f\r ]{0,3}#{1,6}([\t\n\v\f\r ].*)?$`)
)

// spaces is the whitespace of the heading syntax and of the text the
// gate trims off a heading: the characters of its [[:space:]].
const spaces = "\t\n\v\f\r "

// fence is what closes and opens a fenced code block: a line that starts
// with three backticks, whatever follows them. Quoted markdown inside is
// not structure, so neither its links nor its headings count.
const fence = "```"

func init() { rule.Register(links{}) }

// links is the doc-links check.
type links struct{}

var _ rule.Rule = links{}

func (links) Name() string { return Name }

func (links) Describe() string {
	return "a relative link in a living doc whose file, directory or heading anchor does not exist"
}

// Run checks every living doc below the root and reports one FAIL
// finding per broken target or broken anchor, at the link.
//
// A broken link is never an error. A living doc or a linked markdown
// file the rule cannot read is: a verdict over the other links would
// rest on an unknown.
func (links) Run(ctx rule.Context) ([]finding.Finding, error) {
	var found []finding.Finding
	anchors := make(anchors)
	for _, file := range scope(ctx.Root) {
		more, err := checkFile(ctx.Root, file, anchors)
		if err != nil {
			return nil, err
		}
		found = append(found, more...)
	}
	return found, nil
}

// scope lists the living docs below root that exist and are regular
// files, relative to root with forward slashes. A fixed entry is listed
// as it is; a *.md entry takes the markdown files directly below its
// directory, sorted, hidden files left out as a shell glob leaves them
// out. A listed document that does not exist is left out silently.
func scope(root string) []string {
	var files []string
	for _, entry := range livingDocs {
		if dir, ok := strings.CutSuffix(entry, "/*.md"); ok {
			entries, err := os.ReadDir(filepath.Join(root, dir))
			if err != nil {
				continue // no such directory: nothing below it to check
			}
			for _, e := range entries {
				name := e.Name()
				if strings.HasSuffix(name, ".md") && !strings.HasPrefix(name, ".") &&
					regular(filepath.Join(root, dir, name)) {
					files = append(files, dir+"/"+name)
				}
			}
			continue
		}
		if regular(filepath.Join(root, entry)) {
			files = append(files, entry)
		}
	}
	return files
}

// checkFile walks the non-fenced lines of the living doc at file and
// validates every link on them. dir is the file's directory below the
// root: a relative target resolves against it, a bare #anchor against
// the file itself.
func checkFile(root, file string, anchors anchors) ([]finding.Finding, error) {
	data, err := os.ReadFile(under(root, file))
	if err != nil {
		return nil, err
	}
	dir := filepath.Dir(file)
	var found []finding.Finding
	inFence := false
	for n, line := range lines(data) {
		if strings.HasPrefix(line, fence) {
			inFence = !inFence
			continue
		}
		if inFence {
			continue
		}
		// rest is the line as the gate reads it, and at maps every byte
		// of rest to its column in the line: a finding points at where
		// the link is written, not at where the cuts before it moved it.
		rest := line
		at := make([]int, len(line))
		for i := range at {
			at[i] = i
		}
		// A code span is literal text, never link structure: remove one
		// span at a time, not everything between the first and the last
		// backtick, so that a real link between two spans survives.
		for {
			span := codeRe.FindStringIndex(rest)
			if span == nil {
				break
			}
			rest, at = rest[:span[0]]+rest[span[1]:], append(at[:span[0]], at[span[1]:]...)
		}
		for {
			m := linkRe.FindStringIndex(rest)
			if m == nil {
				break
			}
			match := rest[m[0]:m[1]]
			col := at[m[0]]
			rest, at = rest[m[1]:], at[m[1]:] // past this match, whatever it holds
			// The target is what the last ( of the match opens: the
			// text of a link may hold a parenthesis of its own.
			target, _ := strings.CutSuffix(match, ")")
			target = target[strings.LastIndex(target, "(")+1:]
			switch {
			case strings.HasPrefix(target, "http://"),
				strings.HasPrefix(target, "https://"),
				strings.HasPrefix(target, "mailto:"):
				continue
			}
			target = strings.TrimSuffix(strings.TrimPrefix(target, "<"), ">") // [text](<path>)
			path, anchor := target, ""
			if i := strings.Index(target, "#"); i >= 0 {
				path, anchor = target[:i], target[i+1:]
			}
			path = strings.ReplaceAll(path, "%20", " ")

			// resolved is the target below the root: the linking file
			// for a bare #anchor, else the path next to it. The shell
			// joins the two without cleaning them, so that `..` behind a
			// symlink resolves as the filesystem resolves it.
			resolved := file
			if path != "" {
				resolved = dir + "/" + path
				ok, err := exists(under(root, resolved))
				if err != nil {
					return nil, err
				}
				if !ok {
					found = append(found, broken(file, n+1, col+1, fmt.Sprintf(
						"Link to \"%s\" is broken: %s does not exist.", target, filepath.Clean(resolved))))
					continue
				}
			}
			// Only a markdown file has headings: an anchor on another
			// file, on a directory or on a path already reported above
			// is not judged.
			if anchor == "" || !strings.HasSuffix(resolved, ".md") || !regular(under(root, resolved)) {
				continue
			}
			ok, err := anchors.has(root, resolved, anchor)
			if err != nil {
				return nil, err
			}
			if !ok {
				found = append(found, broken(file, n+1, col+1, fmt.Sprintf(
					"Link to \"%s\" is broken: no heading \"%s\" in %s.", target, anchor, filepath.Clean(resolved))))
			}
		}
	}
	return found, nil
}

// anchors holds the heading slugs of the markdown files read so far, by
// path as a link resolved it: a file that many links point at is read
// once.
type anchors map[string]map[string]bool

// has says whether the markdown file at file has a heading whose slug is
// anchor. The file is read on first use.
func (a anchors) has(root, file, anchor string) (bool, error) {
	slugs, ok := a[file]
	if !ok {
		var err error
		if slugs, err = readSlugs(root, file); err != nil {
			return false, err
		}
		a[file] = slugs
	}
	return slugs[anchor], nil
}

// readSlugs returns the heading slugs of the markdown file at file, the
// gate's anchor_slugs. A heading is an ATX heading outside a fenced
// block. Its slug is GitHub's: lowercased, every character but letters,
// digits, _ and - dropped, every whitespace character a dash. A slug
// that appears again gets -1, -2 and so on, in document order; a
// heading with no text, or none left after the slug, makes no slug.
func readSlugs(root, file string) (map[string]bool, error) {
	data, err := os.ReadFile(under(root, file))
	if err != nil {
		return nil, err
	}
	slugs := make(map[string]bool)
	seen := make(map[string]int)
	inFence := false
	for _, line := range lines(data) {
		if strings.HasPrefix(line, fence) {
			inFence = !inFence
			continue
		}
		if inFence || !headingRe.MatchString(line) {
			continue
		}
		// The gate's four cuts of a heading line: leading whitespace,
		// the hashes, the whitespace after them and trailing whitespace.
		text := strings.TrimLeft(line, spaces)
		text = strings.TrimLeft(text, "#")
		text = strings.TrimLeft(text, spaces)
		text = strings.TrimRight(text, spaces)
		s := slug(text)
		if s == "" {
			continue
		}
		if count, dup := seen[s]; dup {
			seen[s] = count + 1
			s = fmt.Sprintf("%s-%d", s, count+1)
		} else {
			seen[s] = 0
		}
		slugs[s] = true
	}
	return slugs, nil
}

// slug is the gate's slug_github. The gate drops and dashes by the C
// locale's classes and lowercases bytes; letters are taken as Unicode
// letters here and lowercased as Unicode does, which is what GitHub
// makes of a heading, so the two agree wherever a heading is ASCII.
func slug(text string) string {
	var b strings.Builder
	for _, r := range text {
		switch {
		case unicode.IsLetter(r) || unicode.IsDigit(r) || r == '_' || r == '-':
			b.WriteRune(unicode.ToLower(r))
		case unicode.IsSpace(r):
			b.WriteByte('-')
		}
	}
	return b.String()
}

// broken is the finding of one broken link: a FAIL at the link, naming
// the target as it is written.
func broken(file string, line, col int, message string) finding.Finding {
	fix := fixAnchor
	if strings.Contains(message, "does not exist.") {
		fix = fixTarget
	}
	return finding.New(finding.Fail, id, file, line, col, message, fix)
}

// lines splits a file as the gate's `IFS= read -r` reads it: at every
// newline, and a last line that has none. A carriage return stays in its
// line, as it does for the gate.
func lines(data []byte) []string {
	if len(data) == 0 {
		return nil
	}
	return strings.Split(strings.TrimSuffix(string(data), "\n"), "\n")
}

// under is rel below root, joined as the shell joins them and not
// cleaned: `..` behind a symlink resolves as the filesystem resolves it.
func under(root, rel string) string { return root + "/" + rel }

// regular says whether path is a regular file, as the gate's `[ -f ]`
// does: a symlink to one counts; a directory, a dangling symlink and
// anything stat cannot reach do not.
func regular(path string) bool {
	info, err := os.Stat(path)
	return err == nil && info.Mode().IsRegular()
}

// exists says whether the gate's `[ -e ]` holds: os.Stat succeeds for a
// directory too. A path that leads through a file, a dangling symlink
// and a name too long do not exist, as stat rejects them. Any other
// failure is one the rule cannot read, so it is returned.
func exists(path string) (bool, error) {
	_, err := os.Stat(path)
	switch {
	case err == nil:
		return true, nil
	case errors.Is(err, fs.ErrNotExist), errors.Is(err, syscall.ENOTDIR),
		errors.Is(err, syscall.ENAMETOOLONG), errors.Is(err, syscall.ELOOP):
		return false, nil
	}
	return false, err
}
