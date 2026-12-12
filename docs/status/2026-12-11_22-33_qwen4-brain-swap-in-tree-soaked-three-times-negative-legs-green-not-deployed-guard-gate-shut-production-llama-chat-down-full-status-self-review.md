# Qwen4 brain swap for llama-chat: in tree, soaked three times, negative legs 13 of 13 green, NOT deployed (guard gate shut); production llama-chat down since 21:32 — full status and self-review

_2026-12-11 22:35 CET, evo-x2. One task: make `Qwen4-35B-A3B-Uncensored-AD-Q5_K_M` the default brain of `services.llama-chat`,
in Nix, verified, deployed, verified live. Written on owner order; a point-in-time snapshot (later state is appended at the end, never rewritten)._

## Scope line

**Verified in the resumed context (fresh commands, 22:06 to 22:33):**

| Fact | Command or artifact | Reading |
| --- | --- | --- |
| HEAD | `git rev-parse --short HEAD` | `c843f518d` at 22:06:11, `4fa148de5` at 22:12:54, `3f5e220c2` at 22:33:01 (three moves in 27 minutes, other sessions committing) |
| Swap intact at HEAD | `git show HEAD:modules/nixos/services/llama-chat.nix` at `4fa148de5` | `loadMode` default `"mmap"` (:534), `modelPath` default the Qwen4 shard 1 (:557), `alias` default `"qwen4-35b-a3b-uncensored"` (:563), `memoryMax` default `"64G"` (:627); working copy identical to HEAD for the five swap files (`git diff --quiet HEAD`) |
| Module changes since the proven rev | `git diff af2e39f34..HEAD -- modules/nixos/services/llama-chat.nix` | comments and one option description only; `flake.lock` moved one small input (revCount 607 to 608), not nixpkgs |
| Negative legs | job 0BB, `~/.cache/qwen4-trial/nix/neg-lints-llamachat2.log` | `13 passed, 0 failed`, rc 0, 59 min 26 s (4 eval legs, 9 build legs of the `llamachat` group) |
| Swap commits | `git log -S'Qwen4-35B-A3B-Uncensored' -- modules/nixos/services/llama-chat.nix` | first commit naming the shard: `5250b9c7d` (20:46); the module was touched by 5 commits today (`5250b9c7d`, `27131c397`, `43715f5be`, `232cfc77e`, `64b54e20f`); 20 commits touch the swap's five files since; all heuristic daemon commits that carry other sessions' files too |
| Running generation | `readlink /run/current-system`, `ls /nix/var/nix/profiles/` | `brsqjbad8016a1jpyfwvnvwpkgfhr3zl-nixos-system-evo-x2-27.05.20261206.f13cc22`, profile `system-1044-link` (21:00), newest deploy log `2026-12-11_20-22-31.log`; the socket unit's description still names `qwen3.6-35b-a3b-aggressive` |
| Production llama-chat | `busctl get-property … llama_2dchat_2esocket … ActiveState`, `ss -ltnH 'sport = :8850'` | socket `inactive`, 0 listeners on 8850 at 22:06:56, 22:08:27 |
| Socket timeline | `journalctl -u llama-chat.socket --since '2026-12-11 21:25:00'` | closed 21:32:25; then cycling: listening 21:48:07, 21:51:22, 21:52:47, 21:53:28, 21:55:00, 22:04:17 and closed again each time (last close 22:06:13) |
| Who cycles it | `journalctl _COMM=sudo --since 21:25` | 82 `slot_soak.sh` runs under `~/.cache/bl-llama/` (77 naming `qwen4-35b-a3b-uncensored`, 4 `small`, 1 `bonsai-2.5-27b-q2_0`); each of the 6 later runs starts within 1 s of a socket close (21:48:26, 21:51:33, 21:53:02, 21:53:38, 21:55:19, 22:06:13); transient unit `llama-chat-slot-soak.service` (`/run/systemd/transient/`) started 22:06:33, active at 22:08; 0 sudo lines since 21:31 name my `qwen4-trial` directory |
| Box at 22:06 | `/proc/loadavg`, `/proc/pressure/io`, `/proc/meminfo`, guard journal | load 61.9 / 126.2 / 147.7; io PSI some avg10 13.3 %, avg60 37.4 %, avg300 48.5 %; MemAvailable 43.9 GB; SwapFree 1.4 GB of 65.0 GB; 9 IO-PAUSE trips in the hour (last: #15900 at 22:05:34) |
| Trial boundaries | `grep` over `~/.cache/qwen4-trial/run{1,2,3,3b}.log` | production socket stopped 19:27:30, 20:56:22, 21:19:48, 21:24:18; each log ends with a restore line (`llama-chat.socket=active listeners_8850=1`) at 20:10:33, 21:19:11, 21:23:57, 21:30:23 |

**Verified earlier in this session (artifacts on disk under `~/.cache/qwen4-trial/`, read then; the arm boundaries and probe lines were re-read now):**
render check build rc 0 (`nix/build-test6.log`); evo-x2 toplevel eval rc 0 in a frozen worktree at `af2e39f34` (`nix/toplevel-eval.log`, 17 min); the four trial logs and their journals (`run2/journal-qwen4-131k.log`, 13,301 lines; `run3b/journal-hipblaslt.log`); formatter 0 changed; TODO gate rc 0.

**NOT verified (and why):**
- The swap in the running system: NOT deployed. Generation 1044 still names Qwen3.6.
- Live behaviour of the new brain under the real unit: catalogue, first real load, one real turn, the consumers (`inboxclean`, crush through ai-meter). Not started, nothing is deployed.
- A toplevel eval at HEAD: the proof covers `af2e39f34`. Since then: comments, one option description, the negative-test script and other sessions' files (home-assistant, broadwell, kaby tests).
- The size of the mmap versus none difference: trial 1's `none` arm ran inside an IO storm (load 194 to 313), so "5x slower" is confounded; only the resident-table difference is structural.
- Any effect of `ROCBLAS_USE_HIPBLASLT=1`: trial 3b overlapped another session's Qwen4 soak (its first run is 14 s before my arm), so its 202 s cold start measures a loaded box.
- `--lazy-mode on` in the router's child on llama.cpp 1.1.1: only `--load-mode` was read from a child's journal, on 1.1.0.
- Vision (mmproj) behaviour of the Qwen4 shards; sha256 of the shards; whether llama-chat has a Gatus check (the runbook says no, library row 27 says yes).
- Generation 1044's profile anchor and boot entry (other addenda say "not anchored"; not probed here).
- The memory number of a calm cold start: every cold start measured today ran on a loaded box.
