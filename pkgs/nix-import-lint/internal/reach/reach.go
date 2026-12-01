// Package reach holds the reference graph and answers what is used by the
// entrypoints.
package reach

import "github.com/larsartmann/systemnix/nix-import-lint/internal/nixlex"

// Edge is one reason a file is used: a reference in another file, a
// discovery rule, a script. From is empty for an entrypoint or a script
// reference.
type Edge struct {
	From string
	To   string
	Pos  nixlex.Pos
	How  string
}

// Graph stores every edge, by source and by target.
type Graph struct {
	out map[string][]Edge
	in  map[string][]Edge
}

// New returns an empty graph.
func New() *Graph {
	return &Graph{out: map[string][]Edge{}, in: map[string][]Edge{}}
}

// Add records that from uses to.
func (g *Graph) Add(from, to string, pos nixlex.Pos, how string) {
	e := Edge{From: from, To: to, Pos: pos, How: how}
	g.out[from] = append(g.out[from], e)
	g.in[to] = append(g.in[to], e)
}

// Uses returns the edges leaving from.
func (g *Graph) Uses(from string) []Edge { return g.out[from] }

// Importers returns the edges that use target.
func (g *Graph) Importers(target string) []Edge { return g.in[target] }

// Reachable returns every node reachable from roots over the edges.
func (g *Graph) Reachable(roots []string) map[string]bool {
	seen := map[string]bool{}
	queue := append([]string(nil), roots...)
	for len(queue) > 0 {
		node := queue[0]
		queue = queue[1:]
		if node == "" || seen[node] {
			continue
		}
		seen[node] = true
		for _, e := range g.out[node] {
			queue = append(queue, e.To)
		}
	}
	return seen
}
