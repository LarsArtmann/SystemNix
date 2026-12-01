package refs

import (
	"regexp"
	"strings"
)

// scriptToken is what a path to a .nix file looks like inside a script,
// whatever prefix it carries: $root/lib/x.nix, ${repo}/lib/x.nix,
// ./modules/x.nix.
var scriptToken = regexp.MustCompile(`[A-Za-z0-9_./@%+-]+\.nix\b`)

// ScriptRefs lists the repository .nix files a non-Nix file names. Scripts
// spell paths with arbitrary prefixes ($root/lib/x.nix, ${repo}/lib/x.nix),
// so every suffix starting at a slash boundary is tried until one names a
// file. isFile answers for repository-relative slash paths.
func ScriptRefs(text string, isFile func(string) bool) []string {
	var out []string
	for _, token := range scriptToken.FindAllString(text, -1) {
		for rest := token; ; {
			if isFile(rest) {
				out = append(out, rest)
				break
			}
			cut := strings.IndexByte(rest, '/')
			if cut < 0 {
				break
			}
			rest = rest[cut+1:]
		}
	}
	return out
}
