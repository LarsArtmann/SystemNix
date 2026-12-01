package nixlex

import "testing"

// FuzzLex checks that no input panics the lexer and that every token lies
// inside the source.
func FuzzLex(f *testing.F) {
	for _, seed := range []string{
		"", "{ }", "x = import ./a.nix;", "x = import ./${n};", "s = \"a${b}c\";",
		"s = ''\n  ''${x}''\\n''\n'';", "/* a /* b */ c */", "u = github:o/r?ref=v;",
		"p = <nixpkgs/lib>", "s = \"never closed", "s = ''never closed", "/* never",
		"x = a.${b}.c;", "y = '''''';", "z = /${x};", "w = ''\\",
	} {
		f.Add(seed)
	}
	f.Fuzz(func(t *testing.T, src string) {
		toks, _ := Lex([]byte(src), "readDir")
		for _, tk := range toks {
			if tk.Start.Offset < 0 || tk.Start.Offset > tk.End.Offset || tk.End.Offset > len(src) {
				t.Fatalf("token %q spans [%d, %d) in %d bytes", tk.Text, tk.Start.Offset, tk.End.Offset, len(src))
			}
		}
	})
}
