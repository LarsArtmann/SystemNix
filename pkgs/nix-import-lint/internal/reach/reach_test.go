package reach

import (
	"slices"
	"testing"

	"github.com/larsartmann/systemnix/nix-import-lint/internal/nixlex"
)

func TestGraphEdges(t *testing.T) {
	t.Parallel()
	g := New()
	g.Add("a.nix", "b.nix", nixlex.Pos{Line: 3}, "path")
	g.Add("a.nix", "c.nix", nixlex.Pos{Line: 4}, "path")
	g.Add("x.nix", "b.nix", nixlex.Pos{Line: 9}, "string")
	g.Add("a.nix", "b.nix", nixlex.Pos{Line: 5}, "path")

	if got := len(g.Uses("a.nix")); got != 3 {
		t.Fatalf("a.nix uses 3 edges, got %d", got)
	}
	if got := len(g.Importers("b.nix")); got != 3 {
		t.Fatalf("b.nix has 3 incoming edges, got %d", got)
	}
	if e := g.Importers("b.nix")[0]; e.From != "a.nix" || e.Pos.Line != 3 || e.How != "path" {
		t.Fatalf("importer edge: %+v", e)
	}
	if uses := g.Uses("nothing.nix"); len(uses) != 0 {
		t.Fatalf("an unknown node uses nothing, got %+v", uses)
	}
}

// graphForReach builds a graph with a cycle through the flake and an island.
func graphForReach() *Graph {
	g := New()
	g.Add("flake.nix", "a.nix", nixlex.Pos{}, "path")
	g.Add("flake.nix", "b.nix", nixlex.Pos{}, "path")
	g.Add("a.nix", "c.nix", nixlex.Pos{}, "path")
	g.Add("b.nix", "c.nix", nixlex.Pos{}, "path")
	g.Add("c.nix", "a.nix", nixlex.Pos{}, "path")
	g.Add("island.nix", "isle.nix", nixlex.Pos{}, "path")
	g.Add("", "scripted.nix", nixlex.Pos{}, "named by x.sh")
	return g
}

func TestReachable(t *testing.T) {
	t.Parallel()
	g := graphForReach()

	reach := g.Reachable([]string{"flake.nix"})
	want := []string{"a.nix", "b.nix", "c.nix", "flake.nix"}
	got := make([]string, 0, len(reach))
	for n := range reach {
		got = append(got, n)
	}
	slices.Sort(got)
	if !slices.Equal(got, want) {
		t.Fatalf("reachable from flake.nix: got %q, want %q (a cycle must end, an island must stay out)", got, want)
	}
	if reach := g.Reachable([]string{"missing.nix"}); !reach["missing.nix"] || len(reach) != 1 {
		t.Fatalf("a root counts as reached even without edges: %v", reach)
	}
	if reach := g.Reachable([]string{"", "scripted.nix"}); len(reach) != 1 || !reach["scripted.nix"] {
		t.Fatalf("the empty root is ignored and a script-named file is a root: %v", reach)
	}
	if reach := g.Reachable(nil); len(reach) != 0 {
		t.Fatalf("no roots, nothing reached: %v", reach)
	}
}
