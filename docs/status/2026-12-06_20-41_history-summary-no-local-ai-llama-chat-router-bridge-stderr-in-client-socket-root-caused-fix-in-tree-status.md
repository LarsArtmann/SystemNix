# history.home.lan/summary has no working local AI: root cause found, fix in tree — status 2026-12-06 20:41 (evo-x2)

Owner question: why does `https://history.home.lan/summary` have no access to working local AI?
Session span 18:47 → 20:41 CET. Read-only on the host except one `GET /health` through the public
socket and one throwaway A/B pair of user-scope units (removed in the same command). No deploy and no
commit by this session; the auto-commit daemon swept each edit as it landed.

## §a. Answer

The summary's model call is browser-history → ai-meter (`http://127.0.0.1:8107/v1/llama-chat`) → the
llama-chat public socket `:8850`. That socket has been broken since today's 13:42 deploy (gen 1040)
put llama-chat into router mode, in two stacked ways:

| # | Cause                                                                                                                                                                                                                                                                     | When it bites                                                  | What the client sees                                                                                                              |
| - | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------- |
| 1 | The per-connection bridge's stderr lands in the client socket. `llama-chat@` sets `StandardOutput = "socket"` and leaves `StandardError` at its default (the stdout stream); router mode put `psi-wait-gate` into the bridge and the gate prints a verdict on every path. | ALWAYS since 13:42, calm box or storm. Still live on gen 1041. | The response opens with `OK: llama-chat-request — admitted …` or `WAIT: …` where the status line belongs: malformed HTTP, so 502. |
| 2 | Socket ceiling. `MaxConnections = 4` was sized for bridges that dial and relay; a gate-parked bridge lives up to 1800 s and keeps waiting after its client disconnects, so four of them fill the socket.                                                                  | io PSI some avg10 of 30 or more.                               | systemd RESETS every further connection: `llama-chat.socket: Too many incoming connections (4), dropping connection`.             |

The request behind the question (18:39:47) died through #2, with #1 waiting behind it: four bridges
started at 18:34:30 and 18:34:40 (the 18:34 report's own probes) held the four slots until their 1800 s
deadline, so all four attempts were reset within 0.9 s.

#2 is live-fixed (the ceiling is 64 since gen 1041 switched at 19:23:52). #1 is fixed in tree
(`StandardError = "journal"`, 20:06) and NOT deployed: until the next switch, `/summary` still fails,
now through #1 alone.

A third, older limit stays after both fixes: the backend is on-demand, so the first request after idle
pays the gate plus a multi-minute cold load, and browser-history's stream-create call gives up after
5 min (`context deadline exceeded`, live 2026-12-05 22:03 and 2026-12-06 11:09, before the router
deploy). Last served AI on this instance: 2026-12-02 22:05, when the model was resident.

## §b. Evidence (all read in this session)

| Claim                                                     | Probe                                                                                                        | Reading                                                                                                                                                                                                    |
| --------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| The summary reaches ai-meter and ai-meter reaches `:8850` | `journalctl -u browser-history --since 2026-12-06`                                                           | 18:39:46 `GET /summary` 200; `AI request sent`, `ai.stream.base_url` `http://127.0.0.1:8107/v1/llama-chat`, model `qwen3.6-35b-a3b-aggressive`                                                             |
| The client's connection was reset                         | same                                                                                                         | 4 × `Failed to create stream … 502 Bad Gateway … upstream unreachable: Post "http://127.0.0.1:8850/v1/chat/completions": read tcp …: read: connection reset by peer`, 18:39:47.094 → .948, retries 2, 3, 4 |
| systemd dropped it at the ceiling                         | whole journal 18:34:25 → 19:12                                                                               | 4 × `llama-chat.socket: Too many incoming connections (4), dropping connection` at 18:39:47.048, .178, .429, .862 (2 more at 18:38:57)                                                                     |
| The ceiling was 4 and full                                | gen 1040 `llama-chat.socket`; `busctl … llama_2dchat_2esocket … Socket`                                      | file `MaxConnections=4`; live `MaxConnections 4`, `NConnections 4`, `NAccepted 352`, `NRefused 33`                                                                                                         |
| Four bridges were parked in the gate retry loop           | `/proc/<pid>/task/*/children` of the bridge pids                                                             | 4 × `bash … llama-chat-proxy-conn` started 18:34:30 / 18:34:40, each with a `sleep 15` child; gone by 19:12, `NConnections 0`                                                                              |
| The router is weightless, so every request meets the gate | `GET /v1/models` on `:8851`                                                                                  | both presets (`bonsai-2.5-27b-q2_0`, `qwen3.6-35b-a3b-aggressive`) `status.value` `unloaded`                                                                                                               |
| #1: the gate's verdict opens the HTTP response            | raw `GET /health` through `:8850`, 19:24, gen 1041                                                           | byte 1 is `OK: llama-chat-request — admitted after 1 check(s), 0s (IO PSI some avg10=2.19% < 30%)`, then `HTTP/1.1 200 OK … {"status":"ok"}`                                                               |
| The unit has no stderr routing                            | `/run/current-system/etc/systemd/system/llama-chat@.service`                                                 | `StandardOutput=socket`, no `StandardError` line                                                                                                                                                           |
| #1 is the unit, not the gate binary                       | A/B in the user manager (systemd 262.2), same bridge script writing one line to stderr and one HTTP response | A (deployed shape): client got the stderr line first, journal 0 lines. B (`StandardError=journal`): clean `HTTP/1.1 200 OK`, journal 1 line                                                                |
| Why the fix is not live                                   | `/var/log/systemnix-deploys/`                                                                                | 14:48, 14:55, 14:58, 15:01 refused (`deploy exited code=12`, IO storm, guard trip inside 60 min); the 18:36 attempt switched gen 1041 at 19:23:52, before the stderr fix existed in the tree               |

Why the bridge journal read as empty (the 18:34 report §d.1 "the bridges print nothing"): the verdicts
were never in the journal, they went to the client socket. That report's §f.1 ("split-test the
bridge … see whether the gate prints anything at all") is answered by the 19:24 probe. Its §b line
"the real fix is in the gate path and is not started" is now named: #1.

## §c. Changed (each swept into its own daemon commit)

- `modules/nixos/services/llama-chat.nix` (`5ec1158e1`): `StandardError = "journal";` on the
  `llama-chat@` template. Bridge output, gate verdicts included, goes to the instance journal.
- `tests/test-llama-chat-accelerator.nix` (`09527292a`, `47267463e`): two pins (bridge stderr routed
  to the journal; `MaxConnections` at least 64). Also corrected the `--parallel 1` needle, which had
  left this check red since the router wave: the router command line ends with the flag and the needle
  demanded a trailing space (pristine `e5fceca54` build: `FAILED for: igpu: ExecStart lost --parallel 1`).
- `docs/services/llama-chat.md` (`6e33b3360`): Operations bullet "A bridge's stderr reaches the
  CLIENT", with the ten-second probe and its storm caveat.
- `docs/services/browser-history.md` (`47267463e`): the "always-on … instant first token" claim about llama-chat
  replaced by the on-demand truth, the 5-min deadline and the 502 signature.
- `TODO_LIST.md` (`d71013aa5`) + `docs/todo/ai-stack.md` (`c57e09beb`): the two existing rows corrected in place (see §e).

## §d. Verification

Detached worktree at `6e33b3360`, `checks.x86_64-linux.llama-chat-accelerator`, `--no-link`:

| Leg                                       | Result                                                                   |
| ----------------------------------------- | ------------------------------------------------------------------------ |
| fix + pins + corrected needle             | rc 0                                                                     |
| stderr routing removed                    | rc 1, `FAILED for: bridge: stderr is not routed to the journal …` (only) |
| `--parallel 1` turned into `--parallel 4` | rc 1, `FAILED for: igpu: ExecStart lost --parallel 1 …` (only)           |
| `MaxConnections` turned back to 4         | rc 1, `FAILED for: socket: MaxConnections is back under 64 …` (only)     |

## §e. Open

1. Deploy the stderr fix, then verify: on a calm box `curl -si --max-time 60 http://127.0.0.1:8850/health | head -1`
   prints `HTTP/1.1 200 OK`, the verdict lines are in `journalctl -u 'llama-chat@*'`, and `/summary`
   is served. Not proven by this session: the end to end completion in router mode (the 23.4 GB cold
   load has never been observed to finish inside browser-history's 5-min stream-create deadline on this box).
2. The endpoint-aware gate stays open (`docs/todo/ai-stack.md` row "Make the llama-chat router bridge
   gate endpoint-aware"). Folded into that row, no new row minted: a parked bridge outlives its
   client by up to 1800 s, and `llama-vlm-<name>@` / `fastflowlm@` share the `StandardOutput = "socket"`
   shape (latent: their bridges are silent on the normal path).
3. Harvest note: both follow-ups live on rows that already existed, so this report mints none and
   corrects both surfaces in place; the queue row keeps its `[ready]` tag for the deploy-and-verify step.
4. The daemon commits carry heuristic messages. They were not amended.
