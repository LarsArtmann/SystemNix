package refs

import (
	"testing"

	"github.com/larsartmann/systemnix/nix-import-lint/internal/nixlex"
)

var aliases = []string{"root", "self", "inputs.self"}

// tree is the repository the extraction cases run against.
var tree = MapFS{
	".":                       {Dir: true},
	"flake.nix":               {},
	"lib/default.nix":         {},
	"lib/ports.nix":           {},
	"lib":                     {Dir: true},
	"modules/nixos/services":  {Dir: true},
	"modules/nixos/caddy.nix": {},
	"tests/shared.nix":        {},
}

// summary renders a reference set as "kind:to" lines, in source order.
func summary(src string) []string {
	set, problems := Extract("tests/shared.nix", []byte(src), aliases, tree)
	if len(problems) != 0 {
		panic(problems)
	}
	var out []string
	for _, r := range set.Refs {
		out = append(out, r.Kind.String()+":"+r.To)
	}
	return out
}

var extractCases = []struct {
	name string
	src  string
	want []string
}{
		{"path to file", `x = import ../lib/ports.nix;`, []string{"file:lib/ports.nix"}},
		{"path to directory", `x = import ../lib;`, []string{"directory:lib"}},
		{"bare relative path to file", `x = lib/ports.nix;`, nil},
		{"self directory is a directory reference", `x = ./../.;`, []string{"directory:."}},
		{"renamed file is missing", `x = import ../lib/old-ports.nix;`, []string{"missing:lib/old-ports.nix"}},
		{"path climbing out of the repository is ignored", `x = import ../../other/x.nix;`, nil},
		{"absolute path literal is not a repository reference", `x = /var/lib/foo.conf;`, nil},
		{"comment does not reference", `# x = import ../lib/ports.nix;`, nil},
		{"indented string does not reference", "x = ''\n  import ../lib/ports.nix\n'';", nil},
		{"interpolated last segment", `x = import ../modules/nixos/services/${file};`, []string{"dynamic directory:modules/nixos/services"}},
		{"string joined onto root", `x = root + "/lib/ports.nix";`, []string{"file:lib/ports.nix"}},
		{"string in parentheses", `x = import (root + "/lib/ports.nix");`, []string{"file:lib/ports.nix"}},
		{"aliased string", `x = "${root}/lib/ports.nix";`, []string{"file:lib/ports.nix"}},
		{"self aliased string", `x = "${inputs.self}/lib/ports.nix";`, []string{"file:lib/ports.nix"}},
		{"interpolated path base", `x = "${../lib}/ports.nix";`, []string{"file:lib/ports.nix", "directory:lib"}},
		{"renamed file behind root is missing", `x = root + "/lib/gone.nix";`, []string{"missing:lib/gone.nix"}},
		{"renamed file behind alias is missing", `x = "${root}/lib/gone.nix";`, []string{"missing:lib/gone.nix"}},
		{"unanchored string that resolves", `x = builtins.readFile "/lib/ports.nix";`, []string{"file:lib/ports.nix"}},
		{"unanchored string that does not resolve is silent", `x = "the port is not in /lib/gone.nix";`, nil},
		{"foreign tree string is silent", `x = prev.path + "/pkgs/applications/office/default.nix";`, nil},
		{"interpolated directory string", `x = import (inputs.self + "/modules/nixos/services/${mod}.nix");`, []string{"dynamic directory:modules/nixos/services"}},
		{"bare filename is a candidate", `x = mod "caddy.nix" "caddy";`, []string{"filename:caddy.nix"}},
		{"two references in one list", `imports = [ ../lib/ports.nix ../lib/default.nix ];`, []string{"file:lib/ports.nix", "file:lib/default.nix"}},
		{"nested interpolation path", `x = "${lib.optionalAttrs true { path = ../lib/ports.nix; }}";`, []string{"file:lib/ports.nix"}},
		{"string joined onto a bound directory", `let fixture = root + "/lib"; in auditWith "${fixture}/ports.nix";`, []string{"directory:lib", "file:lib/ports.nix"}},
		{"literal joined onto a bound directory", `let d = ../lib; in x = d + "/ports.nix";`, []string{"directory:lib", "file:lib/ports.nix"}},
		{"literal joined onto a path", `x = ../lib + "/ports.nix";`, []string{"directory:lib", "file:lib/ports.nix"}},
		{"bound directory bound by an alias string", `let fixture = "${root}/lib"; in "${fixture}/ports.nix";`, []string{"directory:lib", "file:lib/ports.nix"}},
		{"missing file below a bound directory", `let fixture = root + "/lib"; in "${fixture}/gone.nix";`, []string{"directory:lib", "missing:lib/gone.nix"}},
		{"binding with a computed value is not a base", `let fixture = a + b; in "${fixture}/ports.nix";`, nil},
		{"binding shadowed later resolves below both", `let d = ../lib; d = ./modules; in x = d + "/ports.nix";`, []string{"directory:lib", "missing:tests/modules", "file:lib/ports.nix"}},
		{"attribute named like a binding above a nested string", `attr = { inner = "${x}"; }; y = attr + "/ports.nix";`, nil},
		{"a file binding is not a directory base", `let pkg = import ../lib/ports.nix { }; in x = "${pkg}/bin/tool";`, []string{"file:lib/ports.nix"}},
}

func TestExtract(t *testing.T) {
	t.Parallel()
	for _, tc := range extractCases {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			if got := summary(tc.src); !equal(got, tc.want) {
				t.Fatalf("summary(%q)\n got %q\nwant %q", tc.src, got, tc.want)
			}
		})
	}
}

func TestExtract_Problems(t *testing.T) {
	t.Parallel()
	_, problems := Extract("a.nix", []byte(`x = "unterminated`), nil, tree)
	if len(problems) != 1 || problems[0].Pos.Line != 1 {
		t.Fatalf("problems = %v, want one on line 1", problems)
	}
}

func TestExtract_Position(t *testing.T) {
	t.Parallel()
	set, _ := Extract("tests/shared.nix", []byte("a = 1;\nb = import ../lib/ports.nix;\n"), aliases, tree)
	if len(set.Refs) != 1 {
		t.Fatalf("refs = %v, want one", set.Refs)
	}
	if got := set.Refs[0].Pos; got != (nixlex.Pos{Offset: 18, Line: 2, Col: 12}) {
		t.Fatalf("position = %+v", got)
	}
}

var siteCases = []struct {
	name string
	src  string
	want []Site
}{
		{
			"static operand",
			`names = builtins.attrNames (builtins.readDir ../lib);`,
			[]Site{{Fn: "readDir", Dir: "lib"}},
		},
		{
			"root string operand",
			`all = lib.filesystem.listFilesRecursive (root + "/lib");`,
			[]Site{{Fn: "listFilesRecursive", Dir: "lib", Recursive: true}},
		},
		{
			"computed operand has no directory",
			`names = builtins.attrNames (builtins.readDir cfg.secretsDir);`,
			[]Site{{Fn: "readDir"}},
		},
		{
			"not a directory enumeration",
			`x = lib.readFile ./a.nix;`,
			nil,
		},
}

func TestSites(t *testing.T) {
	t.Parallel()
	for _, tc := range siteCases {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			set, _ := Extract("tests/shared.nix", []byte(tc.src), aliases, tree)
			var got []Site
			for _, s := range set.Sites {
				s.Pos = nixlex.Pos{}
				got = append(got, s)
			}
			if !equalSites(got, tc.want) {
				t.Fatalf("sites = %+v, want %+v", got, tc.want)
			}
		})
	}
}

func TestScriptRefs(t *testing.T) {
	t.Parallel()
	files := map[string]bool{"lib/lock-audit.nix": true, "tests/default.nix": true}
	isFile := func(p string) bool { return files[p] }
	cases := []struct {
		name string
		text string
		want []string
	}{
		{"repo relative", `nix-instantiate --parse lib/lock-audit.nix`, []string{"lib/lock-audit.nix"}},
		{"dot slash", `cp ./lib/lock-audit.nix "$tmp"`, []string{"lib/lock-audit.nix"}},
		{"variable prefix", `neuter "$root/lib/lock-audit.nix"`, []string{"lib/lock-audit.nix"}},
		{"brace variable", `cp "${repo}/lib/lock-audit.nix" out`, []string{"lib/lock-audit.nix"}},
		{"harness mutation word", `'append:tests/default.nix:{ }'`, []string{"tests/default.nix"}},
		{"unknown file is not a reference", `nix-instantiate --eval "$tmp/flake.nix"`, nil},
		{"bare filename has no directory", `mod "caddy.nix"`, nil},
		{"twice", `a lib/lock-audit.nix; b lib/lock-audit.nix`, []string{"lib/lock-audit.nix", "lib/lock-audit.nix"}},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			if got := ScriptRefs(tc.text, isFile); !equal(got, tc.want) {
				t.Fatalf("ScriptRefs(%q) = %q, want %q", tc.text, got, tc.want)
			}
		})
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

func equalSites(a, b []Site) bool {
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
