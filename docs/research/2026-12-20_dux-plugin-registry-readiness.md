# Dux Shell plugin registry: which of our plugins belong there

Readiness assessment, 2026-12-20. Question from the owner: should some of our Dux
Shell plugins go into the official registry? Short answer: yes, for four of the
fourteen we maintain, and one of those is one rename, one license file and one
screenshot away from a valid submission. The other ten should stay out for now:
three duplicate fuller plugins, three need a private backend, one reads a
SystemNix unit's state, two are too narrow to be worth the maintenance, and one
(Dual WAN Monitor) measures less than its name promises.

Every fact below was read from the registry's own files at commit `215cdbc`
(2026-12-19) and from Dux Shell at the revision this repository locks
(`d23ea4f6`, 2026-12-17). Section 9 lists the commands.

## 1. Verdict

| Group                 | Plugins                                             | Reason                                                                                                        |
| --------------------- | --------------------------------------------------- | ------------------------------------------------------------------------------------------------------------- |
| Submit first          | Snippets Launcher (`paste-snippets`, in dms-paste)  | Generic, in use daily, already in its own public repository, close to unique                                  |
| Extract, then submit  | NPU Monitor, Service Health (Gatus), BTRFS Snapshot | Unique in the registry and generic, but they live in this repository, which cannot be listed from (section 4) |
| Hold                  | Dual WAN Monitor                                    | Unique, but it measures less than its name promises (section 6)                                               |
| Skip: duplicate       | GPU Monitor, Server Resources, Task Radar           | The registry lists fuller equivalents (section 3)                                                             |
| Skip: private backend | CRM Monitor, DNS Blocker Stats, Quotaboard          | The backend or the repository is private, so nobody else could run the plugin                                 |
| Skip: SystemNix state | Offline Banner                                      | Reads the state file of this repository's `offline-banner` unit                                               |
| Later, optional       | Sops Secrets Monitor, Camera Monitor                | Unique but narrow: sops-nix users; eMeet Pixy owners (its better home is `emeet-pixyd`)                       |

## 2. What a listing means

The registry is `duxlabs-dev/dux-plugin-registry` ("Official and third party
plugins and themes for Dux Shell"): 449 plugin entries and 50 theme directories
at `215cdbc` (2026-12-19), 113 stars and 359 forks when read on 2026-12-20.
The shell always has it active:
`dms plugin install <id>` resolves against it
(`core/internal/registries/registries.go`, `officialURL`), and the store at
`duxlabs.dev/plugins` is built from it.

An entry is one JSON file, `plugins/<github-username>-<plugin-name>.json`. Two
validators run on every pull request (`.github/workflows/validate-pr.yml`):

- `.github/generate.py --validate`: required fields, the `id` pattern, no
  duplicate `id` or `name` in the registry.
- `.github/validate_links.py`: the screenshot URL answers, the repository URL
  answers, `path` exists (GitHub contents API), and `id` and `name` in the entry
  equal the fields in the repository's `plugin.json` (fetched from `main`, then
  `master`, on `raw.githubusercontent.com`). Here `id` must be camelCase.

A listing is also a redistribution. The registry's flake fetches every plugin
repository once a day (`nix-prefetch-git`, written to `nix/plugins-prefetch.json`)
and packages the plugin path as `dms-plugin-<id>` for NixOS and Home Manager
(`nix/default.nix`, `nix/module.nix`). Users of `dms plugin install` clone the
repository themselves. So the plugin's repository must be public, small enough
to clone, and licensed to allow that.

## 3. Scorecard

"Unique" means a search over the `name`, `description` and `id` of all 449
entries found no plugin doing the same thing. The schema column is Dux Shell's
own manifest schema at `d23ea4f6`
(`.agents/skills/dms-plugin-dev/assets/plugin-schema.json`), run with
`jsonschema` over every manifest we own.

| Plugin               | Where                        | Unique in the registry                                 | Manifest against the schema | Host repository license | Verdict              |
| -------------------- | ---------------------------- | ------------------------------------------------------ | --------------------------- | ----------------------- | -------------------- |
| Snippets Launcher    | dms-paste `plugins/snippets` | Near: `personalDictionary`                             | Fails: `id` has a hyphen    | None (no LICENSE file)  | Submit first         |
| NPU Monitor          | `pkgs/dms-plugins/`          | Yes (0 matches)                                        | Fails: `id` has hyphens     | Proprietary (SystemNix) | Extract, then submit |
| Service Health       | `pkgs/dms-plugins/`          | Yes (`uptimeMonitor` is adjacent)                      | Fails: `id` has hyphens     | Proprietary (SystemNix) | Extract, then submit |
| BTRFS Snapshot       | `pkgs/dms-plugins/`          | Yes                                                    | Fails: `id` has hyphens     | Proprietary (SystemNix) | Extract, then submit |
| Dual WAN Monitor     | `pkgs/dms-plugins/`          | Yes                                                    | Fails: `id` has hyphens     | Proprietary (SystemNix) | Hold                 |
| Sops Secrets Monitor | `pkgs/dms-plugins/`          | Yes                                                    | Fails: `id` has hyphens     | Proprietary (SystemNix) | Later, optional      |
| Camera Monitor       | `pkgs/dms-plugins/`          | Yes, for the Pixy                                      | Fails: `id` has hyphens     | Proprietary (SystemNix) | Later, optional      |
| Offline Banner       | `pkgs/dms-plugins/`          | Yes                                                    | Fails: `id` has hyphens     | Proprietary (SystemNix) | Skip                 |
| GPU Monitor          | `pkgs/dms-plugins/`          | No: `amdGpuMonitor`, `amdGpuMonitorRevive`             | Fails: `id` has hyphens     | Proprietary (SystemNix) | Skip                 |
| Server Resources     | `pkgs/dms-plugins/`          | No: the shell's own system monitor, `dankSystemDoctor` | Fails: `id` has hyphens     | Proprietary (SystemNix) | Skip                 |
| Task Radar           | `pkgs/dms-plugins/`          | No: `taskwarrior` and ten more task plugins            | Fails: `id` has hyphens     | Proprietary (SystemNix) | Skip                 |
| CRM Monitor          | `pkgs/dms-plugins/`          | Yes                                                    | Fails: `id` has hyphens     | Proprietary (SystemNix) | Skip                 |
| DNS Blocker Stats    | `pkgs/dms-plugins/`          | Yes                                                    | Fails: `id` has hyphens     | Proprietary (SystemNix) | Skip                 |
| Quotaboard           | `quotaboard/dms-plugin/`     | No: `aiQuotas`, `aiOverviewControl`, `dankAIUsage`     | Passes                      | MIT, but private        | Skip                 |

Before this session every manifest except Quotaboard's failed the schema twice:
the required `capabilities` field was missing, and the `id` carried hyphens.
`capabilities` (`["dankbar-widget"]`) was added to all twelve in-tree manifests
and to the template on 2026-12-20, and the template's `id` became
`systemnixTemplate`. What remains is the `id` pattern on the twelve in-tree
plugins (section 4). The shell's loader does not enforce either field today
(the only reader of `manifest.capabilities` at `d23ea4f6` is
`_deriveLegacySurface` in `quickshell/Services/PluginService.qml`, and nothing
under `core/internal/plugins` checks the `id` pattern), which is why they load.
The registry does enforce both.

## 4. Why nothing in `pkgs/dms-plugins/` can be listed from this repository

1. **License.** `LICENSE` in this repository is a proprietary license ("Unauthorized
   copying, distribution, modification, or use ... strictly prohibited"). A
   listing makes the registry copy and redistribute the plugin daily. Listing
   from here would ask others to break our own license.
2. **Size.** A registry entry points at a repository, with an optional `path`.
   This repository is 188 MB on GitHub (a 356 MiB pack locally).
   `dms plugin install` would clone all of it for a 2 KB widget.
3. **Identity.** Every in-tree `id` is `systemnix-<name>`. The registry requires
   camelCase, and the `id` must equal the Nix `plugins.<attr>` key, the key in
   `plugin_settings.json` and the state file name, so a rename is a change the
   owner sees once (each renamed widget has to be enabled again).

The way out is the one already used for the snippets launcher on 2026-10-16:
move the generic plugins into a small public repository with a permissive
license (one directory per plugin, listed through `path`, as 87 of the 449
entries are), and consume it from SystemNix through a flake input and a home
module, as `dms-paste` is consumed. The in-tree copies go away in the same
change.

## 5. Candidate 1: the snippets launcher

`plugins/snippets` in `LarsArtmann/dms-paste` (public, 326 KB, `master`). It is
a launcher plugin on the `:s` trigger: one plain `.txt` file per snippet in
`~/.local/share/snippets/`, `:s > name` saves the clipboard as a new snippet,
`:s -name` trashes matches, Enter pastes through `dms cl copy` and
`dms cl send-paste`. It uses only stock plugin APIs and the shell's own CLI,
passes every variable to its shell commands as an argument (nothing
user-controlled is interpolated into shell text), and its logic module has
tests in that repository.

The nearest registry plugin is `personalDictionary` ("Text expander for the
launcher"): entries kept in plugin settings and pasted with `wtype`. Ours keeps
plain files a user can edit or sync, captures from the clipboard, and needs no
`wtype` or `wl-clipboard`. The registry treats overlap as acceptable when the
pull request gives the reason (`claude-review.yml`: "Overlap with a listed
plugin when the PR body gives a reason" is a note, without one an issue), so
the description must carry that reason. Writing it is the owner's job (section
7).

What stands between it and a valid entry:

| Gap                          | State                                                                                                                                 |
| ---------------------------- | ------------------------------------------------------------------------------------------------------------------------------------- |
| `id` must be camelCase       | Owner decision, already tracked in dms-paste's TODO. Staged as a validated diff (below)                                               |
| License                      | dms-paste has no LICENSE file. The owner's other plugin repositories use MIT (`emeet-pixyd`, `pink-ribbon`, `quotaboard`)             |
| Screenshot                   | Required, reachable URL. Must show the launcher with the `:s` query typed; snippet text can be private, so the owner captures it      |
| Dependency                   | The delete action runs `trash` (trash-cli). Declare it, or move to the built-in `dms trash put` (a behavior change, so declare first) |
| `compositors`                | `niri` is what runs daily. `any` is defensible (`send-paste` uses `zwp_virtual_keyboard_v1`) but untested here                        |
| Live verification on Dux 2.x | dms-paste's TODO already lists it as `blocked:human`: the 2.1.2 port was never verified in a running session                          |
| Pull request text            | Owner-written, see section 7                                                                                                          |

**Staged entry** (`~/.cache/dux-registry/staging/registry-entry/larsartmann-paste-snippets.json`):

```json
{
  "id": "pasteSnippets",
  "name": "Snippets Launcher",
  "capabilities": ["launcher"],
  "category": "productivity",
  "repo": "https://github.com/LarsArtmann/dms-paste",
  "path": "plugins/snippets",
  "author": "LarsArtmann",
  "description": "Paste multi-line text snippets from the launcher. One plain .txt file per snippet, save the current clipboard as a new snippet with :s > name, recent snippets first, Enter pastes through dms cl send-paste",
  "dependencies": ["trash-cli"],
  "compositors": ["niri"],
  "distro": ["any"],
  "screenshot": "https://raw.githubusercontent.com/LarsArtmann/dms-paste/master/docs/snippets-launcher.png",
  "requires_dms": ">=2.1.2"
}
```

**Validation, with the registry's own scripts** on a local clone at `215cdbc`
with the entry added:

- `generate.py --validate`: passes (fields, `id` pattern, no duplicate `id` or
  `name`).
- `validate_links.py` against the repository as it is today: two errors, both
  owner-side. The repository URL, the `path` and the `name` passed.

  ```
  Screenshot URL unreachable: HTTP 404
  ID mismatch: registry has 'pasteSnippets' but repository plugin.json has 'paste-snippets'
  ```

- `validate_links.py` with `plugin.json` read from the renamed copy instead of
  GitHub: one error left, the screenshot.

**Staged rename** (`~/.cache/dux-registry/staging/dms-paste-rename/rename.diff`,
against dms-paste `30a0775`): `id` in `plugin.json`, `pluginId` in
`SnippetsSettings.qml`, three state and data keys and one comment in
`SnippetsLauncher.qml`. The renamed manifest passes the upstream schema and
passes dms-paste's own `tests/plugin-manifest-check.py` without the
`--id-pattern` override that check carries for exactly this deviation (the
published manifest fails it without the override, which is the control). The
rename also has to touch, in dms-paste: `module.nix` (`plugins.paste-snippets`
becomes `plugins.pasteSnippets`), the three lookups in `flake.nix`'s
`module-contract` check, and the `--id-pattern` argument of its
`plugin-contract` check; and in SystemNix: `modules/nixos/desktop/pastebot-parity-audit.nix`
(`plugin = "paste-snippets"`), two legs in `scripts/negative-test-lints.sh`
(`pastebot` group), and the mentions in `docs/agents/desktop.md`. The Nix-side
checks of that rename were not run: the box was under an IO storm (io PSI 90 %)
while this was written.

## 6. The extract-first candidates and the one on hold

What the registry's reviewer looks at is published
(`.github/workflows/claude-review.yml`, advisory on every pull request):
malware and undisclosed network calls, then convention breaks such as
processes spawned on short intervals, polling where the shell already exposes
the state, hardcoded colors and font sizes instead of Theme tokens, properties
that do not exist, and registry fields that do not match what the code does.
Each plugin below was read against that list.

| Plugin           | Unique because                         | What it needs before a submission                                                                                                                                                                                    |
| ---------------- | -------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| NPU Monitor      | No NPU plugin is listed                | Reads sysfs by spawning `sh`, `ls`, `cat` and `awk` every 5 s: file readers instead. Bar pill only: a popout with load and frequency history. An icon of its own (it shares `developer_board` with the GPU monitor)  |
| Service Health   | No Gatus plugin is listed              | `curl` dependency (the registry prefers built-ins: `dms dl`). One dot and a count: a popout naming the endpoints that are down, click through to the dashboard                                                       |
| BTRFS Snapshot   | No snapshot freshness plugin is listed | A host without the timer shows a red `---` forever: an unavailable state or the schema's `startupCheck`. The SystemNix Prometheus file it reads for chunk allocation hides when absent, but belongs behind a setting |
| Dual WAN Monitor | No WAN or failover plugin is listed    | Reads only the `carrier` flag of two interfaces. It shows neither which WAN carries the default route nor reachability. Either read the routing table (`ip route show default`) or rename it to what it does         |

Two fixes landed in this repository with this assessment: the Service Health
settings default pointed at Gatus on port 9110, retired since 2026-11-08, while
the widget's own fallback and `lib/ports.nix` say 9410 (`ServiceHealthSettings.qml`);
and the manifests of Dual WAN Monitor and Service Health described behavior
their code does not have ("link quality", "dots").

## 7. What the registry expects after listing

- **Support surface.** Each plugin gets a tracking issue on merge
  (`.github/workflows/create-plugin-issue.yml`), where users report problems
  and moderators flag `/broken`, `/unmaintained` or `/deprecated`
  (`MODERATION.md`). The registry had 462 open issues and 30 open pull requests
  when read on 2026-12-20.
- **The repository must stay.** A daily check removes a plugin whose repository
  answers 404, 410 or 451 on three consecutive runs (`.github/check_dead_plugins.py`).
  A plugin flagged broken or unmaintained for six months can be purged.
- **Updates are automatic.** The daily prefetch follows the repository's
  default branch, so a pushed plugin change reaches every Nix user of the
  registry without a registry pull request.
- **Review pace.** Of the newest 200 closed pull requests (opened between
  2026-10-01 and 2026-12-18): 161 merged, 39 closed unmerged; the median time
  to merge was 10 hours, the ninth decile 7 days, the longest 41 days; 114 were
  merged within a day. The oldest open pull request on 2026-12-20 was 50 days
  old (#1123).
- **Generative AI policy** (`CONTRIBUTING.md`): an LLM helping to write code is
  fine, submitting its output unread is not; the author must have read, tested
  and be able to explain every line; the pull request must say when a meaningful
  part of the code was AI generated; and "PRs and issues with AI-written text
  get closed without review". So the pull request, its description and every
  comment on it are the owner's own words. No agent drafts them.

## 8. Decisions for the owner

1. **Rename `paste-snippets` to `pasteSnippets`?** Recommended. The registry
   rejects the current `id`, and dms-paste's TODO already carries the rename as
   a decision. One window: dms-paste (section 5), then SystemNix
   (`pastebot-parity-audit.nix`, the two `pastebot` legs in
   `scripts/negative-test-lints.sh`, the docs) and the lock float. Seen once by
   the owner: the launcher is disabled until it is enabled again, and the
   recents list starts empty.
2. **License dms-paste.** Recommended MIT, like the owner's other plugin
   repositories. Without a license file the default is all rights reserved,
   which contradicts a listing.
3. **`compositors`: `niri` or `any`.** `niri` is tested; `any` claims more than
   has been run here.
4. **`trash-cli`: declare or replace.** Declaring is the honest entry today.
   Replacing it with `dms trash put` is a behavior change to a flow that has
   not been verified live on Dux 2.x, so it belongs after that verification.
5. **Extract NPU Monitor, Service Health and BTRFS Snapshot?** Worth it only
   with the will to answer user issues on them. The shape: a new MIT repository
   with one directory per plugin, consumed here the way `dms-paste` is.

Then the owner's own steps for candidate 1, in order: verify the launcher live
on Dux 2.x (the row in dms-paste's TODO), add the license, capture the
screenshot, push the rename, fork the registry (the `jj-fork-pr-workflow`
skill), add the staged entry as `plugins/larsartmann-paste-snippets.json`, run
the two validators, and open the pull request with the template's checklist
(`.github/pull_request_template.md`) and a description in his own words that
names the overlap with `personalDictionary` and says that the plugin's code was
written with AI assistance.

## 9. Evidence and reproduction

- Registry: `gh api repos/duxlabs-dev/dux-plugin-registry` (metadata, counts),
  a shallow clone at `215cdbc` for `.github/*.py`, the workflows,
  `CONTRIBUTING.md`, `MODERATION.md` and the 449 entries.
- Vocabulary and duplicates: `jq` over `plugins/*.json` of that clone.
- Review pace: `gh api repos/duxlabs-dev/dux-plugin-registry/pulls?state=closed`
  (two pages) with `created_at` and `merged_at`.
- Upstream: `gh api repos/AvengeMedia/DankMaterialShell` resolves to
  `duxlabs-dev/dux-shell` (9,450 stars when read, MIT, latest release v2.2.1 of
  2026-12-18). Schema, registry and clipboard sources were read from the store
  copy of the locked input, `d23ea4f6`.
- Manifests: `jsonschema.Draft7Validator` with the upstream schema over the 15
  manifests under `pkgs/dms-plugins/`, `dms-paste/plugins` and
  `quotaboard/dms-plugin`; before the fix 27 failing lines over 14 manifests,
  after it 12 (the in-tree `id` pattern) with the template and Quotaboard
  passing. `qmllint` (the `--import disable` form of dms-paste's
  `tests/qml-preflight.sh`) parses all 26 plugin QML files clean.
- Staged files and validator outputs: `~/.cache/dux-registry/` (session
  scratch; the entry is reproduced in section 5).

Not verified: the Nix checks of the staged rename (IO storm), and anything
about how the registry's maintainers would judge these plugins beyond their
published criteria.
