package declaration

import (
	"strings"
	"testing"
)

var findBlocksCases = []struct {
	name  string
	src   string
	count int
	want  string
}{
	{"a second header starts a new block", strings.ReplaceAll(good, "# since: 2026-12-01\n", "# since: 2026-12-01\n"+strings.TrimPrefix(good, "\n")), 2, ""},
	{"an unknown key is reported whatever its case", strings.Replace(good, "# since:", "# becAUSE: no\n# since:", 1), 1, `unknown field "because"`},
	{"a field given twice is reported", strings.Replace(good, "# since: 2026-12-01", "# since: 2026-12-01\n# since: 2026-11-01", 1), 1, `field "since" is given twice`},
	{"a key with a space is not a field and ends the block", strings.Replace(good, "# lift: delete", "# lift : delete", 1), 1, `field "lift" is missing`},
}

func TestFind_BlocksAndTypos(t *testing.T) {
	t.Parallel()
	const body = "{ }\n"
	for _, tc := range findBlocksCases {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			got := find(tc.src + body)
			if len(got) != tc.count {
				t.Fatalf("declarations = %d, want %d: %+v", len(got), tc.count, got)
			}
			if tc.want == "" {
				return
			}
			joined := strings.Join(got[0].Problems, "\n")
			if got[0].Status() != Invalid || !strings.Contains(joined, tc.want) {
				t.Fatalf("status %v with problems %q, want Invalid saying %q", got[0].Status(), joined, tc.want)
			}
		})
	}
}
