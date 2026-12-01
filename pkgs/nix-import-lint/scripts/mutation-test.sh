#!/usr/bin/env bash
# Discrimination proof for nix-import-lint.
#
# Every mutant below breaks one rule of the linter on purpose. The test
# suite must fail for each of them: a mutant that passes means the suite
# does not test what it claims. The mutants are applied to a copy of the
# module, never to the working tree.
#
#   scripts/mutation-test.sh             # every mutant
#   scripts/mutation-test.sh 'orphan'    # only mutants whose name matches
set -euo pipefail

module="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cp -r "$module/." "$work/"
cd "$work"
exec python3 - "$@" <<'PY'
import pathlib
import re
import subprocess
import sys

LINT = "internal/lint/"
MUTANTS = [
    ("orphans-never-reported", LINT + "judge.go",
     "if !used && len(a.decls[f.Path]) == 0 {", "if false && !used && len(a.decls[f.Path]) == 0 {"),
    ("dynamic-import-needs-no-filename", LINT + "wire.go",
     "\t\tfor name := range a.names {\n",
     "\t\tfor _, f := range a.inv.Files {\n\t\t\tname := path.Base(f.Path)\n\t\t\tif path.Dir(f.Path) != dirRef {\n\t\t\t\tcontinue\n\t\t\t}\n"),
    ("anchored-missing-reference-ignored", "internal/refs/refs.go",
     "\tif anchored && len(refs) == 0 {", "\tif false && anchored && len(refs) == 0 {"),
    ("declaration-expiry-ignored", "internal/declaration/declaration.go",
     "err == nil && now.After(day.AddDate(0, 0, 1)) {", "err == nil && false && now.After(day.AddDate(0, 0, 1)) {"),
    ("removal-does-not-widen-staged-judgment", LINT + "judge.go",
     "removes := len(commit.Removed) > 0", "removes := false"),
    ("discovery-exclusions-ignored", LINT + "wire.go",
     "if excluded, _ := glob.MatchAny(rule.Exclude, name); !excluded {",
     "if excluded, _ := glob.MatchAny(rule.Exclude, name); !excluded || name != \"\" {"),
    ("script-mentions-are-not-roots", LINT + "wire.go",
     "\t\t\ta.scriptRoots = append(a.scriptRoots, target)\n", ""),
    ("directory-import-reaches-whole-directory", LINT + "wire.go",
     "\t\tif target := r.To + \"/default.nix\"; a.inv.IsNix(target) {\n\t\t\ta.graph.Add(file, target, r.Pos, \"directory import of \"+r.To)\n\t\t}",
     "\t\tfor _, f := range a.inv.Files {\n\t\t\tif strings.HasPrefix(f.Path, r.To+\"/\") {\n\t\t\t\ta.graph.Add(file, f.Path, r.Pos, \"directory import of \"+r.To)\n\t\t\t}\n\t\t}"),
    ("error-exits-clean", "main.go",
     "\t_, _ = io.WriteString(w, text)\n\treturn exitError", "\t_, _ = io.WriteString(w, text)\n\treturn exitClean"),
    ("result-without-analysis", LINT + "lint.go",
     "return &Result{Report: a.report(), a: a}, nil", "return &Result{Report: a.report()}, nil"),
    ("untracked-file-not-reported", LINT + "judge.go",
     "\t\tif f.Untracked {", "\t\tif false && f.Untracked {"),
    ("stale-declaration-accepted", LINT + "judge.go",
     "\tcase used:\n\t\ta.findings = append(a.findings, finding.New(finding.DeclarationStale",
     "\tcase false:\n\t\ta.findings = append(a.findings, finding.New(finding.DeclarationStale"),
    ("discovery-rule-not-cross-checked", LINT + "wire.go",
     "\t\tproblems = append(problems, a.discoveryEvidence(rule)...)\n", ""),
    ("path-in-a-comment-is-a-reference", "internal/nixlex/scan.go",
     "\tcase c == '#':\n\t\tl.lineComment()", "\tcase c == '#':\n\t\tl.advance()"),
    ("invalid-declaration-accepted", LINT + "judge.go",
     "\tcase d.Status() == declaration.Invalid:", "\tcase d.Status() == declaration.Invalid && false:"),
    ("untracked-reference-does-not-block", LINT + "judge.go",
     "(f.Rule == finding.UntrackedFile && a.referencedByChanged(f.Path, commit))", "false"),
]


def run_suite():
    done = subprocess.run(["go", "test", "./...", "-count=1"], capture_output=True, text=True)
    return done.returncode, done.stdout + done.stderr


code, output = run_suite()
if code != 0:
    print("the unmutated suite must pass first:\n" + output)
    sys.exit(2)

pattern = sys.argv[1] if len(sys.argv) > 1 else ""
survived = []
for name, path, old, new in MUTANTS:
    if pattern and not re.search(pattern, name):
        continue
    source = pathlib.Path(path)
    original = source.read_text()
    if original.count(old) != 1:
        print(f"SKIP {name}: anchor found {original.count(old)} times in {path} (update the mutant)")
        survived.append(name)
        continue
    source.write_text(original.replace(old, new))
    code, output = run_suite()
    source.write_text(original)
    failed = [line.split()[2] for line in output.splitlines() if line.startswith("--- FAIL")]
    verdict = "killed" if code != 0 else "SURVIVED"
    print(f"{verdict:9} {name}: {', '.join(failed) or output.strip().splitlines()[-1][:120]}")
    if code == 0:
        survived.append(name)

sys.exit(1 if survived else 0)
PY
