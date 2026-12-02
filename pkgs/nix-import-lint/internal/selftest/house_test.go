package selftest

import (
	"bytes"
	"fmt"
	"go/ast"
	"go/parser"
	"go/scanner"
	"go/token"
	"io/fs"
	"os"
	"path/filepath"
	"testing"
	"unicode"
)

// The house limits of every LarsArtmann Go module (how-to-golang,
// architecture rules): a file is at most maxFileLines lines and a function
// at most maxFuncLines, from its `func` line to its closing brace. Sources
// and documentation are ASCII: gofmt and shellcheck accept any byte, so a
// typographic quote in a comment has no other guard.
const (
	maxFileLines = 300
	maxFuncLines = 30
)

// houseRules collects the violations found while walking the module tree.
type houseRules []string

func (hr *houseRules) inspect(path string, d fs.DirEntry, err error) error {
	switch {
	case err != nil:
		return err
	case d.IsDir():
		if d.Name() == ".git" {
			return fs.SkipDir
		}
		return nil
	}
	name, _ := filepath.Rel(moduleRoot, path)
	switch filepath.Ext(name) {
	case ".go":
		*hr = append(*hr, goFile(filepath.ToSlash(name))...)
	case ".md":
		if line := firstNonASCII(name); line > 0 {
			*hr = append(*hr, nonASCII(name, line))
		}
	}
	return nil
}

func TestHouseRules(t *testing.T) {
	if moduleRoot == "" {
		t.Fatal("go.mod was not found above the working directory")
	}
	var rules houseRules
	if err := filepath.WalkDir(moduleRoot, rules.inspect); err != nil {
		t.Fatal(err)
	}
	for _, violation := range rules {
		t.Error(violation)
	}
}

// goFile reports every violation of one Go file.
func goFile(name string) []string {
	src, err := os.ReadFile(filepath.Join(moduleRoot, filepath.FromSlash(name)))
	if err != nil {
		return []string{name + ": " + err.Error()}
	}
	var out []string
	if line := firstNonASCII(name); line > 0 {
		out = append(out, nonASCII(name, line))
	}
	if lines := bytes.Count(src, []byte("\n")); lines > maxFileLines {
		out = append(out, fmt.Sprintf("%s: %d lines, the limit is %d", name, lines, maxFileLines))
	}
	fset := token.NewFileSet()
	file, err := parser.ParseFile(fset, name, src, 0)
	if err != nil {
		return append(out, name+": "+err.Error())
	}
	for _, decl := range file.Decls {
		if fn, ok := decl.(*ast.FuncDecl); ok {
			out = append(out, longFunction(name, fset, fn)...)
		}
	}
	return append(out, anyUses(name, src)...)
}

// longFunction reports the function when it is over the limit.
func longFunction(name string, fset *token.FileSet, fn *ast.FuncDecl) []string {
	length := fset.Position(fn.End()).Line - fset.Position(fn.Pos()).Line + 1
	if length <= maxFuncLines {
		return nil
	}
	return []string{fmt.Sprintf("%s:%d: %s is %d lines, the limit is %d",
		name, fset.Position(fn.Pos()).Line, fn.Name.Name, length, maxFuncLines)}
}

// anyUses reports every use of `any`, in types and in variadic parameters.
func anyUses(name string, src []byte) []string {
	fset := token.NewFileSet()
	var s scanner.Scanner
	s.Init(fset.AddFile(name, fset.Base(), len(src)), src, nil, 0)
	var out []string
	for {
		pos, tok, literal := s.Scan()
		if tok == token.EOF {
			return out
		}
		if tok == token.IDENT && literal == "any" {
			out = append(out, fmt.Sprintf("%s: `%s` (name the type or use a generic)", fset.Position(pos), literal))
		}
	}
}

// firstNonASCII is the 1-based line of the first byte outside ASCII, or 0.
func firstNonASCII(name string) int {
	src, err := os.ReadFile(filepath.Join(moduleRoot, filepath.FromSlash(name)))
	if err != nil {
		return 0
	}
	at := bytes.IndexFunc(src, func(r rune) bool { return r > unicode.MaxASCII })
	if at < 0 {
		return 0
	}
	return bytes.Count(src[:at], []byte("\n")) + 1
}

func nonASCII(name string, line int) string {
	return fmt.Sprintf("%s:%d: non-ASCII byte (plain quotes, hyphens and three dots only)", name, line)
}
