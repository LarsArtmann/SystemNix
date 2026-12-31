# Snippets launcher: two agent prompts added, Nix-managed, paste path verified — status

**Scope.** This report covers ONE session's work on the `:s` snippets launcher (DMS plugin
`paste-snippets`, `github:LarsArtmann/dms-paste`). VERIFIED: the snippet files exist in
`~/.local/share/snippets/` (`ls -la`), the deployed plugin is byte-identical to the dms-paste
checkout (`cmp` on all four plugin files), `dms cl copy` + `dms cl paste` round-trip in the
live session, `dms cl send-paste` exits 0 inside the niri session, and the new `home.file`
entries eval to two store paths for `evo-x2` (`nix eval` on `home-manager.users.lars.home.file`).
NOT verified: the Ctrl+V keystroke landing in a focused window (not observable from an agent
shell), the deployed generation (nothing was deployed), `nix flake check` (CI is red and the full
walk was not run for a two-file change), and anything outside the snippets launcher. HEAD at
report time: `8ca99ace9` (the daemon had already auto-committed the two snippet files; the
`quickshell.nix` edit was still uncommitted in the tree).

---

## a) Fully done

| #  | Item                                                                                                                                                                                                              | Evidence                                                                                                                                                                                                          |
| -- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1  | Snippet `agent-execute-steps` written (READ / UNDERSTAND / RESEARCH / REFLECT loop), mode 600                                                                                                                     | `~/.local/share/snippets/agent-execute-steps.txt`, 243 bytes                                                                                                                                                      |
| 2  | Snippet `agent-full-status-update` written (the full status-update prompt), mode 600                                                                                                                              | `~/.local/share/snippets/agent-full-status-update.txt`, 650 bytes                                                                                                                                                 |
| 3  | Both snippets moved into the repo at `platforms/nixos/desktop/snippets/*.txt`                                                                                                                                     | committed by the daemon in `8ca99ace9`                                                                                                                                                                            |
| 4  | `home.file` wiring in `platforms/nixos/desktop/quickshell.nix` (`config` block, after `programs.dms-paste.enable`): every `.txt` in that directory becomes a store symlink under `.local/share/snippets/`         | `nix-instantiate --parse` OK, `nix fmt -- <file>` applied, eval lists both entries pointing at `/nix/store/a2kf6dgs…/platforms/nixos/desktop/snippets/*.txt`                                                      |
| 5  | Paste-on-select path read and confirmed in the plugin source: Enter runs `printf '%s' "$1" \| setsid dms cl copy; sleep 0.3; dms cl send-paste` via `Quickshell.execDetached`; Shift+Enter is copy-only by design | `plugins/snippets/SnippetsLauncher.qml:220-257`                                                                                                                                                                   |
| 6  | Deployed plugin matches source                                                                                                                                                                                    | `cmp` SAME on `plugin.json`, `SnippetsLauncher.qml`, `SnippetsLogic.js`, `SnippetsSettings.qml`; dms-paste HEAD `e8928d2` == SystemNix `flake.lock` rev `e8928d21`                                                |
| 7  | Plugin is enabled at runtime                                                                                                                                                                                      | `dms ipc call plugins list` → `paste-snippets [loaded]`; `plugin_settings.json` → `enabled: true`, `snippetsDir: ~/.local/share/snippets`                                                                         |
| 8  | Clipboard leg proven live                                                                                                                                                                                         | `dms cl copy` rc 0; `dms cl paste` returned the probe text; `dms cl history` listed it as ID 381                                                                                                                  |
| 9  | Keystroke leg proven to dispatch                                                                                                                                                                                  | `dms cl send-paste` rc 0 with `WAYLAND_DISPLAY=wayland-1` (same env as the DMS process, read from `/proc/10801/environ`); outside the session it fails `wayland connect … /run/user/1000/wayland-0: no such file` |
| 10 | No paste errors in the DMS journal                                                                                                                                                                                | `journalctl --user -u dms --since "14 days ago"` grep for `snippet                                                                                                                                                |

## b) Partially done

| # | Item                            | What is missing                                                                                                                                                                                                               |
| - | ------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1 | NixOS-managed snippets          | In tree and eval-green, **not deployed**. Until the next `nix run .#deploy` the manual copies in `~/.local/share/snippets/` serve the picker; activation will replace them with store symlinks (HM backs up the plain files). |
| 2 | "Selecting a snippet pastes it" | Copy leg and keystroke dispatch proven; the keystroke landing in the focused window is not observable from an agent shell. Needs one manual Enter on a snippet in a text field.                                               |

## c) Not started

| # | Item                                                                                                        | Why                                                                                                             |
| - | ----------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------- |
| 1 | Deploy of the `quickshell.nix` change                                                                       | Not requested; deploy gates on this box refuse for 60 min after a guard trip and parallel sessions were active. |
| 2 | Migrating the two pre-existing manual snippets (`git-undo-commit.txt`, `nix-flake-check.txt`) into the repo | Out of the request's scope ("add these two"); they stay runtime-managed.                                        |
| 3 | `nix flake check` / negative tests                                                                          | Not run; the change is one `home.file` attrmap, covered by the targeted eval.                                   |
| 4 | CHANGELOG entry for the managed-snippets wiring                                                             | Not written (change is not deployed).                                                                           |
| 5 | `docs/agents/desktop.md` update (snippets dir now has a Nix-managed subset)                                 | Not written.                                                                                                    |

## d) Totally fucked up

Nothing broke. One side effect to own: the verification in §a-9 sent a real Ctrl+V of
`probe-content-456` into whatever window was focused at 05:23. Disclosed to the user in the
session; the text is a harmless marker.

## e) What we should improve

1. **Managed snippets are world-readable.** Store paths are 444; the plugin chmods runtime
   saves to 600 because `~/.local/share/snippets/` sits inside the `@` subvolume with pool
   retention (open row "snippets-vs-snapshots secret exposure", `docs/todo/desktop.md`). The
   managed dir must carry a "no secrets" doctrine; it is stated in the `quickshell.nix` comment
   only, not in `docs/agents/desktop.md`.
2. **Delete on a managed snippet is silently undone.** `:s -name` trashes the symlink; the next
   activation recreates it. A user who deletes a managed snippet will see it return. The
   settings pane (`SnippetsSettings.qml`) could mark store-backed rows as "managed".
3. **The paste path has a fixed `sleep 0.3`.** On a loaded box the launcher may not have closed
   and returned focus in 300 ms; the keystroke would then land in the launcher itself. A
   focus-wait or a longer settle would make it robust (dms-paste change).
4. **`ToastService.showInfo("Pasted snippet")` fires before the paste happens** and regardless
   of its outcome; it is a claim, not a confirmation.
5. **The agent shell cannot see the compositor session** (`WAYLAND_DISPLAY` unset), so every
   desktop-path verification needs `/proc/<dms pid>/environ`. This should be one line in
   `docs/agents/desktop.md` rather than rediscovered per session.
6. **The daemon auto-committed the snippet files with a heuristic message** (`8ca99ace9`, 5 files,
   mixed with another session's edits). The `quickshell.nix` half is still uncommitted, so the
   feature is split across two commits.

## f) Things to get done next

Honest list for this session's scope; there are not 50 real items here, and padding the list
would be ROADMAP noise.

| # | Task                                                                                                                                                                         | Size | Gate           |
| - | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---- | -------------- |
| 1 | Deploy (`nix run .#deploy`) so the two snippets become store symlinks; verify with `readlink ~/.local/share/snippets/agent-execute-steps.txt` and that `:s` still lists them | S    | next deploy    |
| 2 | Manually press Enter on a snippet in a text field and confirm the paste lands                                                                                                | S    | owner, 30 s    |
| 3 | Add "managed snippets: no secrets, delete returns on next activation" to `docs/agents/desktop.md` § Clipboard + Snippets                                                     | S    | none           |
| 4 | Commit the `quickshell.nix` edit with a proper message once the daemon sweeps it (check `git show --stat HEAD` first)                                                        | S    | none           |
| 5 | Decide whether `git-undo-commit` and `nix-flake-check` migrate into the repo too (full Nix management of the dir)                                                            | S    | owner          |
| 6 | CHANGELOG entry after the deploy                                                                                                                                             | S    | deploy         |
| 7 | dms-paste: replace `sleep 0.3` with a focus-conditional wait before `send-paste`                                                                                             | M    | dms-paste repo |
| 8 | dms-paste: show the "Pasted" toast only after `send-paste` exits 0, an error toast otherwise                                                                                 | S    | dms-paste repo |
| 9 | dms-paste: mark store-backed (managed) rows in the picker/settings so a delete is visibly futile                                                                             | M    | dms-paste repo |

**Harvest note:** rows 3, 7, 8 and 9 are deliberately NOT harvested into `TODO_LIST.md` in this
session: the user asked for a report and then to wait, and the queue's intake rules (at most 3
new rows a session, close as many as you mint) make a 4-row harvest from a 2-snippet session a
net negative. They live here until an owner decision or a `docs-health` HARVEST pass.

## g) Questions

1. **Should the whole snippets dir become Nix-managed** (migrate `git-undo-commit` and
   `nix-flake-check` too, and treat `:s > name` saves as temporary), or stay mixed (Nix-managed
   prompts + runtime saves)? I cannot tell which workflow you want for ad-hoc saves.
2. **Deploy now, or let the change ride the next wave?** Deploying costs a full toplevel build on
   a box where parallel sessions trip the deploy gates; not deploying leaves the managed state
   inert until someone deploys for another reason.
