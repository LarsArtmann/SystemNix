package lint

import (
	"fmt"

	"github.com/larsartmann/systemnix/nix-import-lint/internal/declaration"
	"github.com/larsartmann/systemnix/nix-import-lint/internal/finding"
	"github.com/larsartmann/systemnix/nix-import-lint/internal/inventory"
)

// judge classifies every file: used, documented orphan, or a finding.
func (a *analysis) judge() {
	a.stats.Files = len(a.inv.Files)
	for _, f := range a.inv.Files {
		used := a.used[f.Path]
		if used {
			a.stats.Used++
		}
		a.judgeDeclarations(f, used)
		if !used && len(a.decls[f.Path]) == 0 {
			a.stats.Orphans++
			a.orphan(f.Path)
		}
		if f.Untracked {
			a.findings = append(a.findings, finding.New(finding.UntrackedFile, f.Path, 0, 0,
				"the file is on disk but not in the git index", "git add the file: a flake evaluates its tracked files only, so an untracked .nix file is invisible to every eval and build"))
		}
	}
}

// judgeDeclarations judges the file's first declaration, if any, against
// its use; further declarations are a defect on their own.
func (a *analysis) judgeDeclarations(f inventory.File, used bool) {
	decls := a.decls[f.Path]
	if len(decls) > 1 {
		a.findings = append(a.findings, finding.New(finding.DeclarationInvalid, f.Path, decls[1].Line, 1,
			fmt.Sprintf("the file carries %d intentional-orphan declarations; one is enough", len(decls)), "delete every declaration but the first"))
	}
	if len(decls) == 0 {
		return
	}
	d := decls[0]
	switch {
	case used:
		a.findings = append(a.findings, finding.New(finding.DeclarationStale, f.Path, d.Line, 1,
			"the file declares itself an intentional orphan, but something uses it", "delete the declaration", a.usage(f.Path)...))
	case d.Status() == declaration.Invalid:
		a.stats.Orphans++
		a.findings = append(a.findings, finding.New(finding.DeclarationInvalid, f.Path, d.Line, 1,
			"the file is an orphan and its declaration does not say enough", "complete the declaration: every field must state a fact a reader can check", d.Problems...))
	case d.Status() == declaration.Expired:
		a.stats.Orphans++
		a.findings = append(a.findings, finding.New(finding.DeclarationExpired, f.Path, d.Line, 1,
			"the declaration ran past its until date "+d.Until+" and the file is still an orphan", "decide again: import it, delete it, or renew the declaration with a reason that is still true"))
	default:
		a.stats.IntentionalOrphans++
		a.intentional = append(a.intentional, finding.IntentionalOrphan{Path: f.Path, Since: d.Since, Until: d.Until, Reason: d.Reason, Lift: d.Lift})
	}
}

func (a *analysis) usage(path string) []string {
	var out []string
	for _, e := range a.graph.Importers(path) {
		out = append(out, fmt.Sprintf("used by %s (%s)", source(e), e.How))
	}
	return out
}

func (a *analysis) orphan(file string) {
	fix := a.cfg.Hint(file) + ", or declare it intentional:\n" +
		"# nix-import-lint: intentional-orphan\n" +
		"# reason: <what the file is for and why nothing may import it>\n" +
		"# lift: <the observable that ends this status>\n" +
		"# since: " + a.now.Format("2006-01-02")
	a.findings = append(a.findings, finding.New(finding.OrphanFile, file, 0, 0,
		"nothing imports, references or discovers this file", fix, a.orphanEvidence(file)...))
}

// orphanEvidence names what comes close to using the file: an importer
// that is itself unused, a dynamic import that lacks the filename, a
// directory enumeration that never imports.
func (a *analysis) orphanEvidence(file string) []string {
	var out []string
	for _, e := range a.graph.Importers(file) {
		if e.From != "" && !a.used[e.From] {
			out = append(out, fmt.Sprintf("imported only by %s (%s), which is itself unused", source(e), e.How))
		}
	}
	for _, d := range a.dynamic[dir(file)] {
		out = append(out, fmt.Sprintf("%s:%d imports a file of %s dynamically (%s): that counts only for a file whose name appears as a string literal somewhere", d.file, d.pos.Line, dir(file), d.text))
	}
	for _, f := range a.inv.Files {
		for _, s := range a.sets[f.Path].Sites {
			if s.Dir != "" && covers(s, dir(file)) {
				out = append(out, fmt.Sprintf("%s:%d enumerates %s at run time (%s); enumerating is not importing: a run-time import belongs under \"discovery\" in the configuration", f.Path, s.Pos.Line, s.Dir, s.Fn))
			}
		}
	}
	return out
}

// markStaged applies the staged scope. A finding is the commit's to fix
// when the commit changes the finding's file, when the commit removes
// any path (a removal can break a reference or orphan a file anywhere),
// or when a file the commit changes references the untracked file.
func (a *analysis) markStaged() error {
	commit, err := inventory.Staged(a.inv.Root)
	if err != nil {
		return err
	}
	a.scope = finding.ScopeStaged
	removes := len(commit.Removed) > 0
	for i := range a.findings {
		f := &a.findings[i]
		_, changed := commit.Changes[f.Path]
		f.InDiff = removes || changed || (f.Rule == finding.UntrackedFile && a.referencedByChanged(f.Path, commit))
	}
	return nil
}

func (a *analysis) referencedByChanged(path string, commit *inventory.Commit) bool {
	for _, e := range a.graph.Importers(path) {
		if _, changed := commit.Changes[e.From]; changed {
			return true
		}
	}
	for _, s := range a.scriptMentions[path] {
		if _, changed := commit.Changes[s]; changed {
			return true
		}
	}
	return false
}
