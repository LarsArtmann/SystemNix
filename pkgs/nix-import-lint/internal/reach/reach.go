// Package reach holds the import graph and answers what is reachable from
// the entrypoints.
package reach

import "github.com/larsartmann/systemnix/nix-import-lint/internal/nixlex"

// Edge is one reason a file is used: a reference in another file, a
// discovery rule, a script. From is empty for an entrypoint.
type Edge struct {
	From string
	Pos  nixlex.Pos
	How  string
}

// Graph stores incoming edges per target.
type Graph struct {
	edges map[string][]Edge
}

// New returns an empty graph.
func New() *Graph { return &Graph{edges: map[string][]Edge{}} }

// Add records that from uses to.
func (g *Graph) Add(from, to string, pos nixlex.Pos, how string) {
	g.edges[to] = append(g.edges[to], Edge{From: from, Pos: pos, How: how})
}

// Importers returns the edges that use target.
func (g *Graph) Importers(target string) []Edge { return g.edges[target] }

// Reachable returns every node reachable from roots over the edges.
func (g *Graph) Reachable(roots []string) map[string]bool {
	seen := map[string]bool{}
	var queue []string
	for _, r := range roots {
		if r != "" && !seen[r] {
			seen[r] = true
			queue = append(queue, r)
		}
	}
	for len(queue) > 0 {
		node := queue[0]
		queue = queue[1:]
		for _, e := range g.edges[node] {
			if e.From != "" && !seen[e.From] {
				seen[e.From] = true
				queue = append(queue, e.From)
			}
		}
	}
	return seen
}
