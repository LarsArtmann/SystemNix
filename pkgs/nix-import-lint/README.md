# nix-import-lint

Finds `.nix` files that nothing imports, references or discovers, imports whose target does not exist, and intentional-orphan declarations that are stale, malformed or expired.

Written for the missing-import bug: a file is written, the auto-commit daemon sweeps it into the repository, and nothing references it. On 2026-12-01 the sweep found `lib/default.nix` still importing the deleted `lib/images.nix` behind a lazy attribute nobody forced. On 2026-12-02, wiring the linter found `modules/nixos/services/nix-email.nix` referencing `platforms/nixos/secrets/nix-email.yaml`, which existed only on one disk because `.gitignore` (`secrets*`) had swallowed it.

Go, standard library only. One binary, no evaluation of Nix: it reads source text.

## Where it runs

| Surface                               | Scope                                          | When                                                         |
| ------------------------------------- | ---------------------------------------------- | ------------------------------------------------------------ |
| `checks.x86_64-linux.nix-import-lint` | whole tree, from the flake source in the store | `nix flake check`, the pre-commit hook's flake-check leg, CI |
| `.githooks/pre-commit`                | `-staged`: the findings this commit must fix   | every hand-made commit that stages more than docs            |
| `nix run .#nix-import-lint`           | whole tree, from the working directory         | by hand                                                      |

The check is Linux-only: the package sits in the `isLinux` block of `flake/parts/packages.nix`. The package is on the default devShell's PATH on Linux. The hook skips on macOS and refuses a commit when the binary is missing on Linux (it prints the build command). Bypass: `NIX_IMPORT_LINT_SKIP=1`. The auto-commit daemon commits with `--no-verify`, so it passes the hook by construction; the tree check is what binds the daemon's commits.

## Rules

| ID     | Name                | Fires when                                                                                              |
| ------ | ------------------- | ------------------------------------------------------------------------------------------------------- |
| NIL001 | orphan-file         | nothing imports, references or discovers the file, and it carries no declaration                        |
| NIL002 | declaration-stale   | the file declares itself an intentional orphan, but something uses it                                   |
| NIL003 | declaration-invalid | a declaration is malformed or says too little (missing field, short reason, unknown field, future date) |
| NIL004 | declaration-expired | a declaration's `until` date has passed                                                                 |
| NIL005 | dangling-reference  | a path literal points at a file that does not exist                                                     |
| NIL006 | untracked-file      | an untracked `.nix` file is referenced, or referenced by a changed file in the staged scope             |
| NIL007 | discovery-stale     | a `discovery` rule in the configuration no longer matches the code it describes                         |

Exit codes: `0` no finding, `1` findings, `2` no verdict (unreadable configuration, unknown configuration key, a report that could not be written, `-staged` outside a git checkout). A `2` fails the hook and the check: an unanswered question is never a pass.

## What counts as used

A `.nix` file is used when it is reachable from an entrypoint (`flake.nix`) through any of:

- a path literal (`./lib/x.nix`, `../y.nix`);
- a string joined onto the repository root (`"${root}/lib/x.nix"`, `root + "/lib/x.nix"`), with the root aliases named in the configuration;
- a string joined onto a directory bound from a path (`dir + "/${name}.nix"`);
- a directory import that resolves to `dir/default.nix`;
- a directory imported at run time through `readDir` or `builtins.path`, when the directory's basename also appears as a bare string;
- a `discovery` rule in the configuration (see below);
- a mention in a script matched by `scriptGlobs` (a script that evaluates or copies a file is its consumer).

Documentation never counts. Enumerating a directory is not importing it: a `listFilesRecursive` loop is reported as evidence, not as a use.

### Discovery rules

```json
{
  "dir": "modules/nixos/services",
  "exclude": ["_*.nix"],
  "declaredIn": "flake.nix"
}
```

Every `.nix` file under `dir` that does not match an `exclude` counts as used. The rule is cross-checked against `declaredIn`: the file must name the directory, must call `readDir`, and must contain every `exclude` as a string literal. When the code changes and the rule no longer describes it, NIL007 fires on the configuration.

## Declaring an intentional orphan

```
# nix-import-lint: intentional-orphan
# reason: a new Go project copies this scaffold; nothing in this repository may import it
# lift: templates/ leaves this repository, or a discovery rule names templates/ as roots
# since: 2026-06-08
# until: 2027-01-02
```

The lines are consecutive `#` comments. The block can sit anywhere in the file. Fields:

| Field    | Required | Rule                                                                                                                     |
| -------- | -------- | ------------------------------------------------------------------------------------------------------------------------ |
| `reason` | yes      | at least 20 characters; a placeholder (`todo`, `tbd`, `wip`, `fixme`, `n/a`, `none`, `because`, `see above`) is rejected |
| `lift`   | yes      | at least 10 characters: the observable that ends this status                                                             |
| `since`  | yes      | `YYYY-MM-DD`, not in the future                                                                                          |
| `until`  | no       | `YYYY-MM-DD`; expired the day after, which forces a re-review                                                            |

A header spelled differently, an unknown field or a near-miss is reported, never ignored. The moment something starts using the file, NIL002 asks for the declaration to be deleted: a declaration is a statement about an unused file, not a label.

List the register: `nix-import-lint -list-intentional`.

## Configuration

`.nix-import-lint.json` at the repository root (JSON with `//` comments). Every key is optional; an unknown key is an error.

| Key           | Shape                            | Meaning                                                         |
| ------------- | -------------------------------- | --------------------------------------------------------------- |
| `entrypoints` | `string[]`                       | the files everything must be reachable from                     |
| `discovery`   | `{dir, exclude[], declaredIn}[]` | run-time directory imports (see above)                          |
| `scriptGlobs` | `string[]`                       | non-Nix files whose path mentions count as a use                |
| `exclude`     | `string[]`                       | paths the linter does not judge                                 |
| `rootAliases` | `string[]`                       | expressions that evaluate to the repository root inside strings |
| `fixHints`    | `{glob, hint}[]`                 | the fix line shown for an orphan under a path; first match wins |

## The staged scope

`nix-import-lint -staged` judges the commit in the git index. A finding fails the run when the commit:

- changes the finding's file; or
- removes any path (then every finding blocks); or
- concerns an untracked file (NIL006) that a changed file imports or mentions.

Every other finding is reported as already in the tree and does not block. The tree check owns those.

Known limit: a commit that only stops referencing a file does not block, because the staged scope reads the working tree, not the index content.

## Informational modes

| Flag                | Prints                                                                       |
| ------------------- | ---------------------------------------------------------------------------- |
| `-explain PATH`     | why PATH is used or unused, with every source of reference                   |
| `-census`           | every `.nix` file with the source of each reference to it                    |
| `-list-intentional` | the register of intentional orphans                                          |
| `-format json`      | the report as JSON (`tool`, `version`, `scope`, `ok`, `summary`, `findings`) |

`-root` names the repository root (default: the nearest ancestor of the working directory that holds the configuration). `-config` names another configuration file.

## Limits of the model

- No evaluation. A path assembled from data the linter cannot see (an attribute lookup, a `builtins.readFile` result) is invisible; the file then reads as an orphan and needs a `discovery` rule or a declaration.
- NIL005 follows path literals syntactically. It does not know whether the expression is ever forced.
- NIL006 covers `.nix` files only in the working tree. A non-Nix file that is referenced and untracked (`nix-email.yaml`) is invisible to the working-tree sweep and caught by the tree check, which reads the tracked set. Run the tree check after adding a non-Nix file that a module references.
- A path spelled in a file under `scriptGlobs` counts as a use. `scripts/negative-test-lints.sh` is such a file: naming a `.nix` path in a mutation word there makes the file used (NIL002 on a declared file). Use a bracketed glob (`appendg:lib/zz-x[3].nix:...`) for files a test creates.

## Layout

```
cmd/nix-import-lint/     flags, modes, exit codes
internal/config/         configuration file
internal/nixlex/         lexer for Nix source text
internal/refs/           path literals and root-joined strings out of a file
internal/inventory/      git state: tracked, changed and staged files
internal/reach/          the import graph
internal/declaration/    the intentional-orphan declaration
internal/finding/        rules and the report
internal/glob/           the glob dialect of the configuration
internal/lint/           the rules over the graph; the staged verdict
internal/selftest/       house rules and the mutation proof
```

## Tests

`go test ./...` runs the suite; the Nix build runs it in `checkPhase` (`checkFlags = [ "./..." ]`, about 35 s).

- Table tests per package, fixture repositories built in a temporary directory.
- `internal/selftest` `TestHouseRules`, enforced on production and test code: a file of at most 300 lines, a function of at most 30 lines, no identifier `any`, ASCII only.
- `internal/selftest` `TestMutants`: every listed mutant of the production code must be killed by a failing test. A mutant that survives fails the suite.
- Fuzzing: `go test ./internal/nixlex -run '^$' -fuzz FuzzLex -fuzztime 45s`.

In the repository: `CASES=niximportlint bash scripts/negative-test-lints.sh` mutates copies of the tree and requires each NIL marker from the Nix check (NIL001, 002, 003, 004, 005, 007, plus two controls). NIL006 needs a `.git`, which the copies lack; its proof is `internal/lint/staged_test.go`.

```sh
cd pkgs/nix-import-lint && gofmt -l . && go vet ./... && go test -count=1 ./...
go build -o ~/.cache/nix-import-lint/nix-import-lint ./cmd/nix-import-lint
~/.cache/nix-import-lint/nix-import-lint -root .
nix build .#checks.x86_64-linux.nix-import-lint --no-link -L
```

## BuildFlow findings accepted, not fixed

BuildFlow runs at the repository root, which is not a Go project; the scoped form is `buildflow -s "<tool> [pkgs/nix-import-lint]" --format finding`. `golangci-lint` reports 0 findings. What the other tools report on 2026-12-02:

| Tool                                  | Count | Disposition                                                                                                                      |
| ------------------------------------- | ----- | -------------------------------------------------------------------------------------------------------------------------------- |
| `go-auto-upgrade` `jsonv1tov2`        | 4     | declined: `encoding/json` v1 on go 1.26; the module is the first Go code in this repository and does not set the v2 precedent    |
| `go-auto-upgrade` `stdlib2lo`         | 13    | declined: the module is standard library only by decision                                                                        |
| `go-auto-upgrade` `cmpcompare`        | 0     | fixed 2026-12-02 (`cmp.Compare` in both sorts)                                                                                   |
| `erraudit` bare error returns         | 14    | declined: each `fmt.Errorf` site is a message with context; typed error structs would add four types for callers that only print |
| `branching-flow` `INDEX_OUT_OF_RANGE` | 7     | read and guarded at each site                                                                                                    |
| `branching-flow` `FLAG_PARAM`         | 6     | declined: small private helpers whose two callers read better with the flag than split                                           |
| `branching-flow` `PHANTOM-TRANSPOSE`  | 3     | reviewed: same-typed arguments, each call site checked                                                                           |
| `branching-flow` `BOOL_BLIND`         | 2     | the CLI's `-staged` and the JSON/text switch                                                                                     |
| `branching-flow` `large-struct`       | 1     | `lint.Result`: the report's fields                                                                                               |
| `branching-flow` `COMPOSITION_mixin`  | 1     | reviewed                                                                                                                         |
| `io-surface` `io-in-loop`             | 1     | `findRoot` walks up and stats each directory; that is the operation                                                              |

## House rule breaks on record

- `encoding/json` v1 instead of v2 (see the table).
- No `go-finding`: the report format is the module's own (`finding.Report`).
- `samber/lo` not adopted: standard library only.
- Identifier names were chosen without an owner review.
