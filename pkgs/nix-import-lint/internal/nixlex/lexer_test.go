package nixlex

import (
	"strings"
	"testing"
)

// paths returns every path literal in src as "text" or "text${" for a path
// that ends in an interpolation.
func paths(src string) []string {
	toks, _ := Lex([]byte(src))
	var out []string
	for _, t := range toks {
		if t.Kind == KindPath {
			if t.Dynamic {
				out = append(out, t.Text+"${")
			} else {
				out = append(out, t.Text)
			}
		}
	}
	return out
}

// strings_ returns every string literal as a rendered part list: literal
// text as-is, interpolations as "${expr}".
func strings_(src string) []string {
	toks, _ := Lex([]byte(src))
	var out []string
	for _, t := range toks {
		if t.Kind != KindString {
			continue
		}
		var sb strings.Builder
		for _, p := range t.Parts {
			if p.IsInterp {
				sb.WriteString("${")
				sb.WriteString(p.Interp)
				sb.WriteString("}")
			} else {
				sb.WriteString(p.Literal)
			}
		}
		out = append(out, sb.String())
	}
	return out
}

func comments(src string) []string {
	toks, _ := Lex([]byte(src))
	var out []string
	for _, t := range toks {
		if t.Kind == KindComment {
			out = append(out, t.Text)
		}
	}
	return out
}

var pathMustFlagCases = []struct {
	name string
	src  string
	want []string
}{
	{"dotted file", `imports = [ ./a.nix ./b/c.nix ];`, []string{"./a.nix", "./b/c.nix"}},
	{"parent dir", `x = import ../../lib/default.nix;`, []string{"../../lib/default.nix"}},
	{"directory import", `x = import ./lib;`, []string{"./lib"}},
	{"callPackage", `foo = pkgs.callPackage ./pkgs/foo.nix { };`, []string{"./pkgs/foo.nix"}},
	{"self dir", `root = ./.;`, []string{"./."}},
	{"in interpolation", `x = "${./lib}/ports.nix";`, []string{"./lib"}},
	{"nested interpolation", `x = "${if p then "${./a.nix}" else "${./b.nix}"}";`, []string{"./a.nix", "./b.nix"}},
	{"bare relative path", `x = foo/bar.nix;`, []string{"foo/bar.nix"}},
	{"dynamic last segment", `x = import ../modules/${file};`, []string{"../modules/${"}},
	{"dynamic first segment", "x = import ./${name};", []string{"./${"}},
	{"dynamic whole path", "x = import ${./a.nix};", []string{"./a.nix"}},
	{"dynamic with literal tail", `x = ./a/${name}.nix;`, []string{"./a/${"}},
	{"absolute path is a path token", `x = /var/lib/foo.conf;`, []string{"/var/lib/foo.conf"}},
	{"after closing paren", `x = (import ./a.nix).ports;`, []string{"./a.nix"}},
}

func TestPaths_MustFlag(t *testing.T) {
	t.Parallel()
	for _, tc := range pathMustFlagCases {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			if got := paths(tc.src); !equal(got, tc.want) {
				t.Fatalf("paths(%q)\n got %q\nwant %q", tc.src, got, tc.want)
			}
		})
	}
}

func TestPaths_MustNotFlag(t *testing.T) {
	t.Parallel()
	cases := []struct {
		name string
		src  string
	}{
		{"line comment", `# see ./a.nix for details\nx = 1;`},
		{"block comment", `/* mentions ./a.nix and /* nested ./b.nix */ still */\nx = 1;`},
		{"double-quoted prose", `x = "copy ./a.nix to /etc";`},
		{"indented prose", "x = ''\n  see ./a.nix\n'';"},
		{"escaped interpolation", `x = "\${./a.nix}";`},
		{"uri", `url = "github:owner/repo"; y = github:owner/repo.nix;`},
		{"uri with query", `x = github:owner/repo?ref=master;`},
		{"lookup path", `pkgs = import <nixpkgs> { config = {}; };`},
		{"attribute path", `x = services.foo.enable;`},
		{"division", `x = total / count;`},
		{"ellipsis", `{ pkgs, ... }: pkgs.hello`},
		{"lambda without space", `f = x: x`},
		{"indent string with hash", "x = ''\n  # not a comment ./a.nix\n'';"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			if got := paths(tc.src); len(got) != 0 {
				t.Fatalf("paths(%q) = %q, want none", tc.src, got)
			}
		})
	}
}

func TestComments(t *testing.T) {
	t.Parallel()
	cases := []struct {
		name string
		src  string
		want []string
	}{
		{"hash inside string is not a comment", `x = "# not a comment"; # real one`, []string{" real one"}},
		{"hash inside indented string", "x = ''\n  # not a comment\n'';\n# real", []string{" real"}},
		{"two on one line", "# one\n# two", []string{" one", " two"}},
		{"block comment", `/* one */ x = 1; /* two */`, []string{" one ", " two "}},
		{"nested block comment", `/* outer /* inner */ still outer */`, []string{" outer /* inner */ still outer "}},
		{"hash inside interpolation is string text", `x = "${ "# inner" }"; # after`, []string{" after"}},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			if got := comments(tc.src); !equal(got, tc.want) {
				t.Fatalf("comments(%q)\n got %q\nwant %q", tc.src, got, tc.want)
			}
		})
	}
}

func TestStrings(t *testing.T) {
	t.Parallel()
	cases := []struct {
		name string
		src  string
		want []string
	}{
		{"escapes", `x = "a\"b\\c\n\d";`, []string{`a"b\c` + "\n" + `d`}},
		{"escaped interpolation is literal", `x = "\${not_interp}";`, []string{`${not_interp}`}},
		{"interpolation", `x = "${root}/lib/ports.nix";`, []string{"${root}/lib/ports.nix"}},
		{"nested braces in interpolation", `x = "${lib.optionalAttrs (p) { a = 1; }} tail";`, []string{"${lib.optionalAttrs (p) { a = 1; }} tail"}},
		{"nested strings are tokens too", `x = "${if p then "yes" else "no"}!";`, []string{`${if p then "yes" else "no"}!`, "yes", "no"}},
		{"indented keeps text", "x = ''\n  line one\n  line two\n'';", []string{"\n  line one\n  line two\n"}},
		{"indented escapes", `x = ''a''${b} c''\n d'''e'';`, []string{`a${b} c` + "\n" + ` d''e`}},
		{"indented interpolation", "x = ''\n  ${x}\n'';", []string{"\n  ${x}\n"}},
		{"empty string", `x = "";`, []string{""}},
		{"hash inside string", `x = "#fff"; y = 1; # comment`, []string{"#fff"}},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			if got := strings_(tc.src); !equal(got, tc.want) {
				t.Fatalf("strings(%q)\n got %q\nwant %q", tc.src, got, tc.want)
			}
		})
	}
}

func TestPositions(t *testing.T) {
	t.Parallel()
	toks, problems := Lex([]byte("a = 1;\n# comment here\nb = import ./x.nix;\n"))
	if len(problems) != 0 {
		t.Fatalf("unexpected problems: %v", problems)
	}
	var got []string
	for _, tok := range toks {
		switch tok.Kind {
		case KindComment, KindPath:
			got = append(got, itoa(tok.Start.Line)+":"+itoa(tok.Start.Col)+" "+tok.Text)
		}
	}
	want := []string{"2:1  comment here", "3:12 ./x.nix"}
	if !equal(got, want) {
		t.Fatalf("got %q want %q", got, want)
	}
}

func TestUnterminated(t *testing.T) {
	t.Parallel()
	for _, src := range []string{`x = "never ends`, "x = ''\nnever ends", `/* never ends`, `x = "${never ends`} {
		_, problems := Lex([]byte(src))
		if len(problems) != 1 {
			t.Fatalf("Lex(%q) problems = %v, want exactly one", src, problems)
		}
	}
}

func TestWatchedIdentifiers(t *testing.T) {
	t.Parallel()
	toks, _ := Lex([]byte("files = builtins.attrNames (builtins.readDir dir); other = 1;"), "readDir")
	var got []string
	for _, tok := range toks {
		if tok.Kind == KindIdent {
			got = append(got, tok.Text)
		}
	}
	if !equal(got, []string{"readDir"}) {
		t.Fatalf("got %q want [readDir]", got)
	}
}

func TestTrailBeforeString(t *testing.T) {
	t.Parallel()
	toks, _ := Lex([]byte(`a = root + "/lib/ports.nix"; b = import (root + "/x"); c = { } // "/y"`))
	var got [][2]string
	for _, tok := range toks {
		if tok.Kind == KindString {
			got = append(got, tok.Prev)
		}
	}
	want := [][2]string{{"root", "+"}, {"root", "+"}, {"}", "//"}}
	if len(got) != len(want) {
		t.Fatalf("got %v want %v", got, want)
	}
	for i := range want {
		if got[i] != want[i] {
			t.Fatalf("string %d: got %v want %v", i, got[i], want[i])
		}
	}
}

func equal(a, b []string) bool {
	if len(a) != len(b) {
		return false
	}
	for i := range a {
		if a[i] != b[i] {
			return false
		}
	}
	return true
}

func itoa(n int) string {
	if n == 0 {
		return "0"
	}
	var digits []byte
	for n > 0 {
		digits = append([]byte{byte('0' + n%10)}, digits...)
		n /= 10
	}
	return string(digits)
}
