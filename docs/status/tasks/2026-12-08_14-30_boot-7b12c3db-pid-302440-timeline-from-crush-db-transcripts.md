# Freeze #39 (boot 7b12c3db): PID timeline for PID 302440, recovered from crush DB transcripts

Committed 2026-12-08 16:58 CET (the file name carries 14:30, the hour the assembly started), boot `9d597963`, task `Task-Queue-ID: 000001a24b5a0f5cc4f7bde7d54900000000` (item 4 of the five-row stability batch). A research subagent assembled the tables and quotes from the extracted sources below; the manager reviewed them against the sources and corrected three wrong premises of the research brief in the Caveats section.

## Verdict headline

1. The only surviving journal line of PID 302440 is one line of a stdout stream tagged `llama-server[302440]`, written at 2026-11-02 11:26:58: "Nov 02 11:26:58 evo-x2 llama-server[302440]: 292.01.598.434 I slot print_timing: id 2 | task 2 | prompt processing, n_tokens = 411, progress = 0.06, t = 21.48 s / 19.13 tokens per second" (boot-messages.txt line 99650, block header line 99645). `rg -n '302440' boot-messages.txt` returns exactly this one hit.
2. The kernel PID counter of boot `7b12c3db` wrapped three times in the recovered data. PID 302440 was NOT allocated in the last wrap cycle: at 11:26:58 the counter stood just above 209,778 and passed 302,440 only at about 11:29:41. The number 302,440 was therefore handed out in the previous cycle, in which the counter had already reached 1,544,266 at 01:04:21. Statement: PID 302440 was allocated before 01:04:21 on 2026-11-02, so at 11:26:58 the process behind the `llama-server[302440]` stream was at least 10 h 22 min 37 s old (arithmetic in "Bound for PID 302440" below). Older is possible: an earlier cycle cannot be excluded.
3. PID 302440 was not the `llama-chat.service` process and not the `llama-embeddings.service` process. Both exclusions are proven below, each by PID-counter arithmetic plus the census of 2026-11-02 01:53:03.
4. A complete `pgrep -af 'llama-server|llama-chat'` census taken at 2026-11-02 01:53:03 (8 lines, quoted verbatim below) does not contain PID 302440, although PID 302440 had already been allocated by then. At census time, either the process command line no longer matched the census pattern, or the journal stream was opened by PID 302440 but written by a different process.
5. The systemd unit that started the process behind `llama-server[302440]` is NOT recoverable from these sources. By elimination the two module-owned llama units are out; the published 2026-12-08 report assigns the remainder to the manual/unmanaged instance class. What PID 302440 is: the tag of a `llama-server` stdout stream whose only surviving line, at 11:26:58, is a token-timing line at 19.13 tokens per second, 7 min 9 s before the boot's last journal line (11:34:07). It is not the 41.7 GB victim of the 01:26:54 OOM kill (that is PID 2872163 of `llama-chat.service`), and no source line names PID 302440 as a victim of anything (see Caveats).

## Sources and method

Files (sha256 and line counts, taken on 2026-12-08):

```
aecfbbfaabf315849a2d345924992c466b1edafe4b4c96b56c8606227855fd56  journal-pids.tsv     (846 lines)
29c969316b5f15e1212bf02d2b13eed84f772d5e1197d68d48b0264d4bfc8eff  pids-norm.tsv        (846 lines)
9a02f574154298dc82d8e038ef1f94983a047d54b72f95a4bf53aa6e90044c5c  pids-sorted.tsv      (846 lines)
af0b30b7cd43e61a6edabd1ff8eb2f85f89f6d064e3f31a7cc87b5d476c7fdf8  boot-messages.txt    (99,712 lines, 3,811 blocks)
```

All files live in `/home/lars/.cache/tq-000001a24b5a/c1/item4/`; `boot-messages.json` (3,811 lines, one JSON row per message) is the un-flattened input of `boot-messages.txt`.

Method, from the helper scripts (read, not re-run):

1. `dump2.sh` ran read-only SQL (`sqlite3 -readonly -cmd '.timeout 10000' -json`, 900 s timeout) against the crush DB `/home/lars/projects/SystemNix/.crush/crush.db` and wrote JSON rows. The DB has tables `sessions` and `messages`; `messages` carries `role` and a `parts` column (a JSON array of part objects). `messages.created_at` values are 10-digit Unix seconds (1,766,369,591 for the oldest rows; the schema comment claims milliseconds, the stored values are seconds). `dump2.sh` rendered the message time into the local-time string field `t` of each JSON row.
2. `flatten2.sh` (jq) flattened each message into one text block: a header line `>######## <t> <role> <message id> <session id>`, then the parts' fields (`data.content`, `data.text`, `data.thinking`, `data.input`) joined by `=====PART=====` lines. `boot-messages.txt` holds 3,811 blocks, matching the 3,811 messages.
3. `extract-journal.awk` walked `boot-messages.txt` and emitted one TSV row per verbatim journal line matching `Mon DD HH:MM:SS evo-x2 proc[pid]:` or `2026-MM-DDTHH:MM:SS+01:00 evo-x2 proc[pid]:`, with columns: block time, session id (first 8 chars), journal time, proc, pid, rest of line. This produced `journal-pids.tsv` (columns: message time, session, raw journal time, proc, pid, message rest).
4. `norm.awk` normalized journal times (`Oct 25 04:20:07` or ISO with `+01:00`) to `YYYY-MM-DD HH:MM:SS`, kept a format marker (`iso`/`short`), and truncated the message rest at 170 characters: `pids-norm.tsv`.
5. `sortts.awk` produced `pids-sorted.tsv`, the same 846 rows re-keyed for sorting (intermediate; `pids-norm.tsv` is the normalized final).
6. `pids-norm.tsv` columns are: journal time, `iso`/`short` marker, session id (first 8 chars of the crush session id, NOT a boot id), comm (journal identifier), pid, message (truncated at 170 chars). The file is sorted by column 1.
7. Boot attribution: the TSVs carry no boot-id column, so rows are attributed to boot `7b12c3db` by journal time inside the boot's span. The boot is identified in the transcripts by its boot id and by `journalctl --list-boots` output; its span is Fri 2026-10-30 03:33:49 CET to Mon 2026-11-02 11:34:07 CET (quotes below). Of the 846 rows, 216 fall before the boot start (2026-10-25 04:20:07 to 2026-10-30 03:32:02, previous boots) and 630 fall inside the span: 371 with pid other than 1 (the appendix) and 259 `systemd[1]` rows. No row falls after 11:34:07.
8. Every quoted line below is verbatim from `boot-messages.txt` (with its block header) or from a `pids-norm.tsv` row. A redaction pass over the quoted lines found no token, key, password or `Bearer` string (the census was already piped through `scripts/redact-argv.sh` by the historical session).

The boot id, from a tool block at 2026-10-31 00:01:07 (session `ccb5c26f`, header line 18072):

```
7b12c3db-75ba-4d95-b869-01594936b7b5
 -1 b0d70d73d1f14ee6954915145e26e46e Wed 2026-10-28 00:42:49 CET  Fri 2026-10-30 03:32:02 CET
  0 7b12c3db75ba4d95b86901594936b7b5 Fri 2026-10-30 03:33:49 CET  Sat 2026-10-31 00:01:07 CET
```

(lines 18078, 18082, 18083; the first is the boot id, the last two are `journalctl --list-boots` rows)

The same boot's end, from a post-freeze list-boots capture at 2026-11-02 11:37:44 (session `96c7c4de`, header line 97760):

```
-1 7b12c3db75ba4d95b86901594936b7b5 Fri 2026-10-30 03:33:49 CET Mon 2026-11-02 11:34:07 CET
 0 2a64282777784771ae1c53f7279dbdfd Mon 2026-11-02 11:35:45 CET Mon 2026-11-02 11:37:43 CET
```

(lines 97774, 97775; for the current boot `0`, list-boots shows the last journal flush as the end column, so 11:37:43 is not a death time; a second capture at 11:40:56, header line 99184, shows the same two boots with `0 2a642827... Mon 2026-11-02 11:35:45 CET Mon 2026-11-02 11:40:56 CET`, line 99187, followed by "---end of previous boot---" and the previous boot's last lines at 11:34:07, lines 99188-99194)

## PID counter of the boot

Each row of `pids-norm.tsv` is a journal line whose `_PID` belongs to the process that wrote it. For rows from one-shot units (the guard checks, bridge checks, thermal checks, `sudo`, `mount`, `fstrim`, `hm-activate-lars`, and the two llama-chat restarts of 01:27:02 and 01:40:40), the pid was freshly allocated at about that second, so the row marks where the kernel PID counter stood. Within one wrap cycle the counter only climbs. A fresh pid far below the previous credible fresh pid marks a wrap.

Two corrections are applied before calling a row "credible fresh":

- First journal sighting of a long-running daemon is not an allocation. Examples: `llama-server` pid 1428 (first line 17:44:23, pid from boot start), `gatus` 1659008 and 2087351, `signoz-wrapper` 35118, `systemd-journald` 1077, `cv` 24301 and 129848, `bank-sync` 18778 and 1547397, `opencloud` 2041334, `nsfw-server` 1546029, `crm-server` 2476434, `accounts-daemon` 1962114, `node_exporter` 2056, `clickhouse-server` 26472, `forgejo` 17158, `server` 1685, `discordsync` 3093199, `file-renamer` 1545756 and 3164855. Each first sighting sits below an earlier credible fresh pid of the same cycle or above the current cycle's counter, which a fresh allocation cannot do (each such row carries a `daemon first sighting` note in the appendix).
- Concurrent one-shot units can invert by a few seconds (a process allocated earlier can journal later). Example: thermal check 413,190 journaled at 11:32:35 vs guard check 395,050 journaled at 11:32:39, an inversion of 18,140 pids. Real wraps drop much further: the three observed drops are factors of 4.2, 1.9 and 32.8. The wrap rule used below is "fresh pid below the previous credible fresh pid by more than a factor of 1.5", which flags exactly the three wraps.

Credible fresh anchor rows (from `pids-norm.tsv`, verbatim values; full 371-row table in the appendix):

| Journal time        | PID     | comm                         | note                                            |
| ------------------- | ------- | ---------------------------- | ----------------------------------------------- |
| 2026-10-30 03:37:28 | 57467   | thermal-pstate-guard-check   | first credible row, cycle 1 climbing            |
| 2026-10-31 18:16:19 | 2973756 | sev1-bridge-check            | cycle 1 near its top                            |
| 2026-10-31 18:19:09 | 3028260 | sev1-bridge-check            | about 320 pids/s vs the 18:16:19 row            |
| 2026-10-31 18:19:29 | 3033804 | sev1-bridge-check            | last credible fresh pid of cycle 1              |
| 2026-10-31 20:32:18 | 721748  | memory-emergency-guard-check | WRAP 1 happened between 18:19:29 and here       |
| 2026-10-31 20:35:18 | 857512  | memory-emergency-guard-check |                                                 |
| 2026-10-31 20:37:48 | 1059033 | memory-emergency-guard-check | about 1,022 pids/s vs the 20:32:18 row          |
| 2026-11-01 01:40:12 | 2944743 | fstrim                       | last credible fresh pid before 01:04:21         |
| 2026-11-02 01:04:21 | 1544266 | sudo                         | WRAP 2 happened between 11-01 01:40:12 and here |
| 2026-11-02 01:04:26 | 1545599 | hm-activate-lars             |                                                 |
| 2026-11-02 01:04:27 | 1547624 | mount                        |                                                 |
| 2026-11-02 01:07:41 | 1633453 | mount                        | about 446 pids/s vs the 01:04:21 row            |
| 2026-11-02 01:27:02 | 2117368 | llama-server                 | llama-chat restart 1                            |
| 2026-11-02 01:40:37 | 2449540 | llama-server                 | llama-chat restart 2                            |
| 2026-11-02 01:43:44 | 2480960 | memory-emergency-guard-check |                                                 |
| 2026-11-02 01:53:39 | 2708378 | memory-emergency-guard-check | last credible fresh pid of the wrap-2 cycle     |
| 2026-11-02 11:21:58 | 82567   | thermal-pstate-guard-check   | WRAP 3 happened between 01:53:39 and here       |
| 2026-11-02 11:22:04 | 85038   | thermal-pstate-guard-check   |                                                 |
| 2026-11-02 11:22:14 | 94323   | memory-emergency-guard-check |                                                 |
| 2026-11-02 11:23:04 | 130041  | thermal-pstate-guard-check   |                                                 |
| 2026-11-02 11:24:33 | 145159  | memory-emergency-guard-check |                                                 |
| 2026-11-02 11:26:35 | 201109  | thermal-pstate-guard-check   |                                                 |
| 2026-11-02 11:26:45 | 205029  | thermal-pstate-guard-check   |                                                 |
| 2026-11-02 11:26:58 | 209778  | memory-emergency-guard-check | the death-minute guard trip, trip #6008         |
| 2026-11-02 11:27:25 | 230111  | memory-emergency-guard-check |                                                 |
| 2026-11-02 11:29:29 | 296068  | memory-emergency-guard-check |                                                 |
| 2026-11-02 11:32:39 | 395050  | memory-emergency-guard-check | see inversion note above re 413190 at 11:32:35  |

Supporting rows quoted from `pids-norm.tsv`:

- `2026-11-02 11:22:14	short	96c7c4de	memory-emergency-guard-check	94323	 MEMORY EMERGENCY IO-PAUSE (trip #6006, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365` (exact 170-char truncation of pids-norm.tsv)
- `2026-11-02 11:26:58	short	96c7c4de	memory-emergency-guard-check	209778	 MEMORY EMERGENCY IO-PAUSE (trip #6008, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365` (exact 170-char truncation of pids-norm.tsv)
- `2026-11-01 01:40:12	short	f66864fb	fstrim	2944743	 /: 174.1 GiB (186912600064 bytes) trimmed on /dev/disk/by-uuid/0b629b65-a1b7-40df-a7dc-9ea5e0b04959`
- Same second, `systemd[1]`: `fstrim.service: Consumed 26.294s CPU time over 45min 57.937s wall clock time` - so the fstrim process began about 00:54:14 on 11-01, inside the wrap-2 cycle, consistent with a fresh pid 2,944,743 there.
- The fresh-pid anchor row for wrap 2 is the sudo line of the 01:04:21 deploy. From boot-messages.txt line 56932 (block header line 56928, `>######## 2026-11-02 01:57:09 tool b8ffa9ee-77fd-48e4-8b24-3bdcebdbaad3 f66864fb-7d95-48ae-8f4f-7d01309a944e`), verbatim:

```
Nov 02 01:04:21 evo-x2 sudo[1544266]:     lars : TTY=pts/61 ; PWD=/home/lars/projects/SystemNix ; USER=root ; COMMAND=/run/current-system/sw/bin/env LOCALE_ARCHIVE=/run/current-system/sw/lib/locale/locale-archive NIX_PATH=nixpkgs=flake:nixpkgs:/nix/var/nix/profiles/per-user/root/channels PATH=/nix/store/ivgr5b44d7wyf1z3464lzalkkijw2zgx-nix-output-monitor-2.2.0/bin:/home/lars/go/bin:/home/lars/.local/bin:/home/lars/.local/bin:/run/wrappers/bin:/home/lars/.nix-profile/bin:/nix/profile/bin:/home/lars/.local/state/nix/profile/bin:/etc/profiles/per-user/lars/bin:/nix/var/nix/profiles/default/bin:/run/current-system/sw/bin USER=lars /nix/store/zwjfakplz76r5p2wg4s3wqp0a5i2vzzl-nixos-system-evo-x2-26.11.20261015.fe13242/bin/switch-to-configuration test
```

(The corresponding pids-norm.tsv row, `2026-11-02 01:04:21	short	f66864fb	sudo	1544266	     lars : TTY=pts/61 ; PWD=/home/lars/projects/SystemNix ; USER=root ; COMMAND=/run/current-system/sw/bin/env LOCALE_ARCHIVE=/run/current-system/sw/lib/locale/locale-ar`, truncates at 170 chars exactly as shown; no secrets in either version.)

- The two llama-server restart rows are fresh starts, not daemon sightings: their own init lines carry process-internal uptime of about zero, e.g. `Nov 02 01:27:02 evo-x2 llama-server[2117368]: 0.00.000.647 W Setting 'enable_thinking' via --chat-template-kwargs is deprecated.` and `Nov 02 01:40:37 evo-x2 llama-server[2449540]: 0.00.000.817 W Setting 'enable_thinking' via --chat-template-kwargs is deprecated.` (lines 55708 and 55719, block header line 55700).

Allocation rates vary by three orders of magnitude (about 20/s in the calm first stretch, 1,022/s in the 10-31 evening storm), so a bare pid comparison across hours means nothing; only the wrap brackets carry information. pid_max is not stated in the extracted sources; the live host answers 4194304 (`cat /proc/sys/kernel/pid_max`, read 2026-12-08; no file under `platforms/` or `modules/` of this repo sets it, so it is the kernel's 64-bit default).

## Bound for PID 302440

The last wrap cycle (cycle 4) began somewhere between 2026-11-02 01:53:39 (fresh pid 2,708,378) and 2026-11-02 11:21:58 (fresh pid 82,567). Inside it the credible fresh pids climb monotonically: 82,567 (11:21:58), 85,038 (11:22:04), 94,323 (11:22:14), 109,990 (11:22:17), 111,499 (11:22:18), 130,041 (11:23:04), 133,987 (11:23:14), 145,159 (11:24:33), 157,410, 159,769, 177,288, 179,065, 201,109 (11:26:35), 205,029 (11:26:45), 209,778 (11:26:58), 230,111 (11:27:25), 241,959, 248,575, 282,014, 284,723, 296,068 (11:29:29), 325,967, 334,629, 373,061, 375,729, 411,806, 413,190, 395,050 (11:32:39, inversion explained above), 428,027 (11:33:25), 428,970, 429,044, 430,990, 434,918, 434,978, 436,711, 437,496 (11:34:05).

1. Where the counter stood at the death-minute line: the fresh rows bracket 11:26:58 at 205,029 (11:26:45) and 209,778 (11:26:58).
2. When the counter passed 302,440: between 296,068 at 11:29:29 and 395,050 at 11:32:39. Rate: (395,050 - 296,068) / 190 s = 98,982 / 190 = about 521 pids/s. Distance: 302,440 - 296,068 = 6,372 pids; 6,372 / 521 = about 12.2 s. So the counter passed 302,440 at about 11:29:41.
3. The `llama-server[302440]` stream already wrote at 11:26:58, i.e. BEFORE the last cycle reached 302,440. Therefore PID 302440 was not allocated in the last cycle; it is a number left over from the previous cycle (the one between wrap 2 and wrap 3).
4. In that previous cycle the counter had already reached 1,544,266 at 2026-11-02 01:04:21 (the `sudo` row, first fresh pid after wrap 2). Since the counter is monotone inside a cycle, it passed 302,440 before 01:04:21. So PID 302440 was allocated before 2026-11-02 01:04:21.
5. Age arithmetic: 11:26:58 minus 01:04:21 = 10 h 22 min 37 s (01:04:21 + 10:00:00 = 11:04:21; + 00:22:37 = 11:26:58). Statement: PID 302440 was allocated before 01:04:21 on 2026-11-02, so at 11:26:58 the process behind `llama-server[302440]` was at least about 10 h 22 min old at 11:26:58 (exactly 10 h 22 min 37 s at minimum). Older is possible: allocation in an earlier cycle (before wrap 2) cannot be excluded.

Anchors requested for the record: the last fresh PID allocated before 2026-11-02 01:04:21 is 2944743 (`fstrim`, 2026-11-01 01:40:12). The first fresh PIDs after 11:22:14 on 2026-11-02 are 94323 (at 11:22:14 itself), then 109990 (11:22:17), 111499 (11:22:18), 130041 (11:23:04), 133987 (11:23:14), 145159 (11:24:33), and the counter passes 302440 only at about 11:29:41 (item 2 above).

## Exclusions

### llama-chat.service is excluded

The unit's instance alive on the night was killed by kernel OOM at 01:26:52, after 1 d 7 h 15 min of wall clock time. From block header line 55700 (`>######## 2026-11-02 01:53:38 tool ddf0f720-cc55-4feb-9498-e235f8956d3b f66864fb-7d95-48ae-8f4f-7d01309a944e`, session `f66864fb`), verbatim:

```
Nov 02 01:26:52 evo-x2 systemd[1]: llama-chat.service: Main process exited, code=killed, status=9/KILL
Nov 02 01:26:52 evo-x2 systemd[1]: llama-chat.service: Failed with result 'oom-kill'.
Nov 02 01:26:52 evo-x2 systemd[1]: llama-chat.service: Consumed 31.617s CPU time over 1d 7h 15min 34.592s wall clock time, 32.9G memory peak, 11G memory swap peak, 22G read from disk, 10.1G written to disk, 2.7M incoming IP traffic, 2.5M outgoing IP traffic.
```

(lines 55703, 55704, 55705; the kernel OOM attribution line is in the same capture window: `Nov 02 01:26:48 evo-x2 systemd[1]: llama-chat.service: The kernel OOM killer killed some processes in this unit.` in pids-norm.tsv row 440)

Start time of the killed instance, by subtraction: 2026-11-02 01:26:52 minus 1 d = 2026-11-01 01:26:52; minus 7 h = 2026-10-31 18:26:52; minus 15 min 34.592 s = 2026-10-31 18:11:17.408. So the killed instance had run since 2026-10-31 18:11:17. Corroborating rows from pids-norm.tsv (session `f4e30f6b`): at 18:11:17 `llama-chat.service: Main process exited, code=killed, status=9/KILL` and `Failed with result 'signal'`; at 18:11:27 `Scheduled restart job, restart counter is at 1.`; at 18:20:30 `Started llama.cpp chat server (qwen3.6-35b-a3b-aggressive, CPU MoE, native tool calls).` (the wall-clock accounting starts at the kill second while the Started line completes at 18:20:30; both are quoted as they stand - either way the unit ran one continuous instance from 2026-10-31 18:11 until the 01:26:52 kill, so no llama-chat restart occurred in the wrap-2 window (2026-11-01 01:40 to 2026-11-02 01:04) that could have picked up pid 302440).

The later llama-chat instances carry journal PIDs (same block, lines 55708-55712 and 55719-55723), verbatim first lines:

```
Nov 02 01:27:02 evo-x2 llama-server[2117368]: 0.00.000.647 W Setting 'enable_thinking' via --chat-template-kwargs is deprecated. Use --reasoning on / --reasoning off instead.
Nov 02 01:40:37 evo-x2 llama-server[2449540]: 0.00.000.817 W Setting 'enable_thinking' via --chat-template-kwargs is deprecated. Use --reasoning on / --reasoning off instead.
```

The restart-counter rows in pids-norm.tsv: `2026-11-02 01:27:02 ... Scheduled restart job, restart counter is at 1.` and `2026-11-02 01:40:36 ... Scheduled restart job, restart counter is at 2.` (rows 449 and 509). The 01:53:03 census shows 2449540 alive (see next section).

Why PID 302440 cannot be llama-chat's process: PID 302440 was allocated before 01:04:21 (section above). The restart pids 2,117,368 (01:27:02) and 2,449,540 (01:40:40) sit above 1,544,266 in the same post-wrap-2 cycle, whose credible fresh rows climb 1,544,266 (01:04:21) to 2,708,378 (01:53:39) with no wrap in between, so both were allocated after 01:04:21 and neither is 302,440. Any further llama-chat restart before the third wrap would have taken a pid above 2,708,378; a restart after the third wrap could only receive 302,440 when the counter passed it at about 11:29:41, after the `llama-server[302440]` stream had already written at 11:26:58. The instance killed at 01:26:52 was long dead before 11:26:58.

### llama-embeddings.service is excluded

The unit's process in the death boot is PID 2872245, named in the 01:53:03 census (line 55510, quoted in the next section):

```
2872245 /nix/store/sj4rpa8yl90s3nc6m2aiv6v57688rc4q-llama-cpp-0.3.0/bin/llama-server --embedding -m /data/ai/models/gguf/bge-m3.gguf --alias bge-m3 --host 127.0.0.1 --port 8848 --ctx-size 8192 --ubatch-size 2048
```

Its elapsed time, from a `ps` output at 01:53:38 (block header line 55730, `>######## 2026-11-02 01:53:38 tool 39cb247b-878a-423b-a2ce-19395ed883c7 f66864fb-7d95-48ae-8f4f-7d01309a944e`), verbatim:

```
2872245       1  1-07:42:11 63.6  1.2 llama-server
```

(line 55764; ps etime format `1-07:42:11` = 1 day 07:42:11)

Start time by subtraction: 2026-11-02 01:53:38 minus 1 d 07:42:11 = 2026-10-31 18:11:27. So the same process had run from 2026-10-31 18:11:27 to at least 01:53:38 on 11-02 with no restart, and it was allocated in cycle 1 (its pid 2,872,245 sits in the ~2.9M range the counter occupied around 10-31 18:11; the sev1-bridge-check rows 2,973,756 at 18:16:19 and 3,028,260 at 18:19:09 bracket that range). No `Consumed`/wall-clock line for llama-embeddings exists in the extracted sources (grep for `llama-embeddings` with `Consumed|wall clock` returns nothing); the elapsed line is the evidence.

Why PID 302440 cannot be llama-embeddings' process: 2872245 is not 302440; the process held 2872245 continuously from 2026-10-31 18:11:27 through the 01:53:03 census; any later restart before the third wrap would take a pid above 2,708,378, and a restart after the third wrap could only receive 302,440 at about 11:29:41, after the `llama-server[302440]` stream had already written at 11:26:58.

## Census of 2026-11-02 01:53:03

The command (tool-call block of session `f66864fb`, line 55459, message header line 55374 `>######## 2026-11-02 01:52:34 assistant 65daab39-5470-455f-a404-6927f37df900 f66864fb-7d95-48ae-8f4f-7d01309a944e`), verbatim:

```
{"command":"pgrep -af 'llama-server|llama-chat' | /home/lars/projects/SystemNix/scripts/redact-argv.sh; echo ---; ps -eo state,pid,wchan:30,comm --no-headers | awk '$1 ~ /D/' | head -40; echo ---D-count; ps -eo state --no-headers | grep -c D","description":"Census llama processes and D-state processes"}
```

The complete census output (block header line 55502: `>######## 2026-11-02 01:53:03 tool 1499fc9c-ba2a-495d-be79-1731b8f589c7 f66864fb-7d95-48ae-8f4f-7d01309a944e`), the 8 `pgrep -af 'llama-server|llama-chat'` lines verbatim:

```
360804 /nix/store/sj4rpa8yl90s3nc6m2aiv6v57688rc4q-llama-cpp-0.3.0/bin/llama-server -m /data/ai/models/gguf/bge-reranker-v2-m3.gguf --port 8849 -c 8192 -ub 2048 -np 1 --reranking --pooling rank --alias bge-reranker-v2-m3
451740 /nix/store/sj4rpa8yl90s3nc6m2aiv6v57688rc4q-llama-cpp-0.3.0/bin/llama-server -m /data/ai/models/gguf/bge-reranker-v2-m3.gguf --port 8851 -c 8192 -ub 2048 -np 1 --reranking --pooling rank --alias bge-reranker-v2-m3
2449540 /nix/store/gjhyz3wbzlfy683vfy8dy2nmyiv5p1yi-llama-cpp-0.6.0/bin/llama-server -m /data/ai/models/jan/llamacpp/models/qwen3.6-35b-a3b-aggressive/Qwen3.6-35B-A3B-Uncensored-HauhauCS-Aggressive-Q4_K_P.gguf --alias qwen3.6-35b-a3b-aggressive --host 127.0.0.1 --port 8850 --ctx-size 32768 --threads 12 --jinja --chat-template-kwargs {"enable_thinking":false}
2541655 /nix/store/10dxp0qxqxxsyiljrh2kp0xqhz6arhcx-bash-5.3p15/bin/bash /nix/store/7261f1iwk7vc33xkmax69bbx0v57qika-llama-chat-ensure/bin/llama-chat-ensure
2541657 systemctl start llama-chat.service
2809919 /nix/store/sj4rpa8yl90s3nc6m2aiv6v57688rc4q-llama-cpp-0.3.0/bin/llama-server -m /data/ai/models/gguf/bge-m3.gguf --port 8852 -c 8192 -ub 2048 -np 1 --embedding --alias bge-m3
2872245 /nix/store/sj4rpa8yl90s3nc6m2aiv6v57688rc4q-llama-cpp-0.3.0/bin/llama-server --embedding -m /data/ai/models/gguf/bge-m3.gguf --alias bge-m3 --host 127.0.0.1 --port 8848 --ctx-size 8192 --ubatch-size 2048
3467883 /nix/store/sj4rpa8yl90s3nc6m2aiv6v57688rc4q-llama-cpp-0.3.0/bin/llama-server -m /data/ai/models/gguf/bge-m3.gguf --port 8854 -c 8192 -ub 2048 -np 1 --embedding --alias bge-m3
```

(lines 55504 to 55511)

PID 302440 is not in it. At 01:53:03 the census shows exactly: bge-reranker on ports 8849 and 8851 (pids 360804, 451740), the llama-chat unit's server (2449540), the llama-chat-ensure wrapper and its `systemctl start` child (2541655, 2541657), bge-m3 instances on ports 8852, 8848 and 8854 (2809919, 2872245, 3467883). The census gap: PID 302440 had already been allocated (before 01:04:21), so at 01:53:03 either its holder's command line no longer contained `llama-server` or `llama-chat`, or the `llama-server[302440]` journal stream belonged to a process that had opened it earlier while another process wrote on it. Both readings survive; neither is provable from these sources.

## Journal lines of PID 302440

`rg -n '302440' boot-messages.txt` returns exactly one hit, line 99650. Its block header (line 99645) is `>######## 2026-11-02 11:47:45 tool b17b3c19-20d9-470e-9263-147ca9e19c33 96c7c4de-edf4-4a58-a4cf-26e436a20e88`, a post-freeze pull: the tool-call block immediately before it (line 99639) shows the command `journalctl -b -1 --since '2026-11-02 11:22:00' --until '2026-11-02 11:27:30' --no-pager 2>/dev/null | grep -B2 -A12 'trip #6008' | head -40`. The line, verbatim, with its same-second neighbors:

```
Nov 02 11:26:58 evo-x2 memory-emergency-guard-check[209778]: MEMORY EMERGENCY IO-PAUSE (trip #6008, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run-) — pressure persists but nothing pausable; escalation arms after 3 such trips
Nov 02 11:26:58 evo-x2 llama-server[302440]: 292.01.598.434 I slot print_timing: id  2 | task 2 | prompt processing, n_tokens =    411, progress = 0.06, t =  21.48 s / 19.13 tokens per second
Nov 02 11:26:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 02 11:26:58 evo-x2 systemd[1]: Finished Memory emergency guard: sacrifice FastFlowLM before the thrash-freeze cliff (MemAvailable/zram thresholds).
```

(lines 99649, 99650, 99651, 99652; the guard line above is the complete journal line; it also appears untruncated at line 99471 of the same file)

The same llama-server line exists as pids-norm.tsv row 696: `2026-11-02 11:26:58	short	96c7c4de	llama-server	302440	 292.01.598.434 I slot print_timing: id  2 | task 2 | prompt processing, n_tokens =    411, progress = 0.06, t =  21.48 s / 19.13 tokens per second`. The journal line for PID 302440 and the fresh guard trip #6008 (pid 209,778) share the second 11:26:58; no source line names PID 302440 as a victim of the guard or of anything else.

## Caveats

(a) Journal `_PID` semantics. A journal line tagged `proc[pid]` carries the pid of the process that OPENED the stdout stream, stamped by journald at stream-open time; it is not necessarily the process that wrote this particular line. The `llama-server[302440]` tag therefore proves that a process with pid 302440 opened that stream at some point before 11:26:58; it does not prove that the pid-302440 process itself wrote the 11:26:58 line, and it does not prove the stream's owning unit.

(b) PIDs are only comparable inside one wrap cycle. The recovered data shows three counter wraps in about 41 hours of uptime (brackets: 2026-10-31 18:19:29 to 20:32:18, 2026-11-01 01:40:12 to 2026-11-02 01:04:21, 2026-11-02 01:53:39 to 11:21:58) with allocation rates from about 20/s (calm) to about 1,343/s (storm, from 857,512 at 20:35:18 to 1,059,033 at 20:37:48 over 150 s). A pid seen hours earlier is not "the same process" or "an older process" without wrap-cycle reasoning; concurrent one-shot units also invert journal order by seconds (example in the PID counter section). The exact wrap seconds are bracketed, not pinned.

(c) What these sources cannot prove: which systemd unit (if any) started the process behind `llama-server[302440]`. Three premises of the research brief were wrong and are corrected here. (i) PID 302440 is neither a guard nor an OOM victim, and the 41.7 figure does not belong to it: the victim of the 01:26:54 global OOM kill is PID 2872163 of `/system.slice/llama-chat.service` (`Out of memory: Killed process 2872163 (llama-server) total-vm:41726968kB`, lines 60 and 61 of the committed evidence pull `docs/status/tasks/2026-11-02_10-49_boot-7b12c3db-evidence-pull.md`; 41,726,968 kB = 41.7 GB = 39.8 GiB, the figure the freeze ledger labels "41.7 GiB"), while the guard lines at 11:26:58 (trip #6008) name no victim pid. (ii) `pid_max`: live value 4194304 (see the end of the PID counter section). (iii) The freeze moment: the ledger's cut time for freeze #39 is 11:34:07 (`docs/agents/stability.md`), and the sources bracket the boot's end between its last journal line 11:34:07 and the next boot's start 11:35:45; 11:47:45 is only the time of the post-freeze pull, and the queue row's "death-minute" means the minute of the 11:26:58 line, 7 min 9 s before the cut. (iv) No llama-server process census exists for 11:26:58 itself; the only complete census is the 01:53:03 one.

(d) Extract completeness. The transcripts hold only the journal excerpts that the historical sessions happened to pull, and `pids-norm.tsv` truncates message rests at 170 characters (full lines only in `boot-messages.txt`). Absence of a journal line here is not absence in the original journal; the post-freeze sessions could still read boot -1 (`journalctl -b -1` worked at 11:47:45), so further lines may exist beyond what was pulled.

(e) The census output passed through `scripts/redact-argv.sh` before storage, so argv content is as that script left it; no visible redaction markers appear in the 8 quoted lines.

(f) Disposition. The queue rows that asked for the unit (TODO_LIST rows 221 and 3386 and their `docs/todo/stability.md` twins) are closed on this evidence with the class-level answer; the named unit stays unknown. Sources exhausted for the unit name: the boot journal (vacuumed; 13 boots retained on 2026-12-07), the committed evidence pull (no line with that pid), the SigNoz log store (starts 2026-11-21), the autopsy session transcript (it never queried the pid), the crush DB transcripts (this file: one line), backups and snapshots (none covers the journal directory: `platforms/nixos/system/journal-hot.nix` keeps it outside the btrbk set by design, and no backup source list under `modules/nixos/services/` names `/var/log`, `/var/log/journal` or `/var`, grepped 2026-12-08), and `~/.cache/systemnix-forensics/` (51 entries, none older than 2026-11-14). A new source would have to come from off this host.

## Appendix: filtered rows

Complete filtered output for boot `7b12c3db`: every `pids-norm.tsv` row whose journal time falls inside the boot span (2026-10-30 03:33:49 to 2026-11-02 11:34:07) and whose pid is not 1, sorted by time (the file's own order, verified). Produced with the equivalent of the task filter `awk -F'\t' '$2=="7b12c3db" && $4!="1"' pids-norm.tsv`, adapted to the real column layout (the boot id is not a column; the span filter above replaces it). 371 data rows, 3 wrap marker lines, 1 header line.

Columns: journal time, pid, comm, `fresh` (the task's heuristic: comm is not `systemd` AND this pid has not appeared in an earlier row of the table), `note`, session (first 8 chars of the crush session id, for tracing a row back to `boot-messages.txt` blocks). Wrap markers are inserted where a credible fresh pid falls below the previous credible fresh pid by more than a factor of 1.5; rows flagged `daemon first sighting` are first journal lines of already-running processes, not fresh allocations (see the PID counter section), and they do not update the wrap reference.

```
# time	pid	comm	fresh	note	session
2026-10-30 03:37:28	57467	thermal-pstate-guard-check	yes	-	96c7c4de
2026-10-31 17:44:23	1428	llama-server	yes	daemon first sighting (not a fresh allocation)	f4e30f6b
2026-10-31 17:44:42	1428	llama-server	no	pid seen earlier	f4e30f6b
2026-10-31 17:45:30	1428	llama-server	no	pid seen earlier	f4e30f6b
2026-10-31 17:45:48	1428	llama-server	no	pid seen earlier	f4e30f6b
2026-10-31 17:46:16	1428	llama-server	no	pid seen earlier	f4e30f6b
2026-10-31 17:46:57	1428	llama-server	no	pid seen earlier	f4e30f6b
2026-10-31 17:54:06	1428	llama-server	no	pid seen earlier	f4e30f6b
2026-10-31 17:54:06	1428	llama-server	no	pid seen earlier	f4e30f6b
2026-10-31 18:00:41	1428	llama-server	no	pid seen earlier	f4e30f6b
2026-10-31 18:00:41	1428	llama-server	no	pid seen earlier	f4e30f6b
2026-10-31 18:00:41	1428	llama-server	no	pid seen earlier	f4e30f6b
2026-10-31 18:09:10	2832886	system-health-metrics	yes	-	f4e30f6b
2026-10-31 18:11:31	1659008	gatus	yes	daemon first sighting (not a fresh allocation)	f4e30f6b
2026-10-31 18:11:31	1659008	gatus	no	pid seen earlier	f4e30f6b
2026-10-31 18:11:36	2859337	system-health-metrics	yes	-	f4e30f6b
2026-10-31 18:16:19	2973756	sev1-bridge-check	yes	-	f4e30f6b
2026-10-31 18:16:29	2975022	sev1-bridge-check	yes	-	f4e30f6b
2026-10-31 18:16:30	35118	signoz-wrapper	yes	daemon first sighting (not a fresh allocation)	f4e30f6b
2026-10-31 18:16:33	2975111	memory-emergency-guard-check	yes	-	f4e30f6b
2026-10-31 18:16:39	2982790	sev1-bridge-check	yes	-	f4e30f6b
2026-10-31 18:16:49	2986684	sev1-bridge-check	yes	-	f4e30f6b
2026-10-31 18:16:49	2986691	thermal-pstate-guard-check	yes	-	f4e30f6b
2026-10-31 18:16:59	2989668	sev1-bridge-check	yes	-	f4e30f6b
2026-10-31 18:16:59	2989669	thermal-pstate-guard-check	yes	-	f4e30f6b
2026-10-31 18:17:09	2990575	sev1-bridge-check	yes	-	f4e30f6b
2026-10-31 18:17:19	2994868	sev1-bridge-check	yes	-	f4e30f6b
2026-10-31 18:17:29	2995710	sev1-bridge-check	yes	-	f4e30f6b
2026-10-31 18:17:30	35118	signoz-wrapper	no	pid seen earlier	f4e30f6b
2026-10-31 18:17:39	2997558	sev1-bridge-check	yes	-	f4e30f6b
2026-10-31 18:17:49	3001568	sev1-bridge-check	yes	-	f4e30f6b
2026-10-31 18:17:59	3002704	sev1-bridge-check	yes	-	f4e30f6b
2026-10-31 18:18:09	3003577	sev1-bridge-check	yes	-	f4e30f6b
2026-10-31 18:18:09	3003577	sev1-bridge-check	no	pid seen earlier	f4e30f6b
2026-10-31 18:18:19	3007679	sev1-bridge-check	yes	-	f4e30f6b
2026-10-31 18:18:19	3007679	sev1-bridge-check	no	pid seen earlier	f4e30f6b
2026-10-31 18:18:29	3009200	sev1-bridge-check	yes	-	f4e30f6b
2026-10-31 18:18:39	3010010	sev1-bridge-check	yes	-	f4e30f6b
2026-10-31 18:18:49	3016431	sev1-bridge-check	yes	-	f4e30f6b
2026-10-31 18:18:49	35118	signoz-wrapper	no	pid seen earlier	f4e30f6b
2026-10-31 18:18:59	3017727	sev1-bridge-check	yes	-	f4e30f6b
2026-10-31 18:19:09	3028260	sev1-bridge-check	yes	-	f4e30f6b
2026-10-31 18:19:19	3032687	sev1-bridge-check	yes	-	f4e30f6b
2026-10-31 18:19:29	3033804	sev1-bridge-check	yes	-	f4e30f6b
# WRAP 1: fresh pid fell from 3033804 (2026-10-31 18:19:29) to 721748 (2026-10-31 20:32:18); kernel PID counter wrapped in between
2026-10-31 20:32:18	721748	memory-emergency-guard-check	yes	-	f66864fb
2026-10-31 20:35:18	857512	memory-emergency-guard-check	yes	-	f66864fb
2026-10-31 20:37:48	1059033	memory-emergency-guard-check	yes	-	f66864fb
2026-11-01 01:40:12	2944743	fstrim	yes	-	f66864fb
2026-11-01 01:40:12	2944743	fstrim	no	pid seen earlier	f66864fb
# WRAP 2: fresh pid fell from 2944743 (2026-11-01 01:40:12) to 1544266 (2026-11-02 01:04:21); kernel PID counter wrapped in between
2026-11-02 01:04:21	1544266	sudo	yes	-	f66864fb
2026-11-02 01:04:26	1545599	hm-activate-lars	yes	-	c89b9ce7
2026-11-02 01:04:26	1545599	hm-activate-lars	no	pid seen earlier	c89b9ce7
2026-11-02 01:04:26	1545599	hm-activate-lars	no	pid seen earlier	c89b9ce7
2026-11-02 01:04:26	1545599	hm-activate-lars	no	pid seen earlier	c89b9ce7
2026-11-02 01:04:26	1545599	hm-activate-lars	no	pid seen earlier	c89b9ce7
2026-11-02 01:04:26	1545599	hm-activate-lars	no	pid seen earlier	c89b9ce7
2026-11-02 01:04:26	1545599	hm-activate-lars	no	pid seen earlier	c89b9ce7
2026-11-02 01:04:26	1546281	hm-activate-lars	yes	-	c89b9ce7
2026-11-02 01:04:26	1546281	hm-activate-lars	no	pid seen earlier	c89b9ce7
2026-11-02 01:04:26	1546281	hm-activate-lars	no	pid seen earlier	c89b9ce7
2026-11-02 01:04:26	1546281	hm-activate-lars	no	pid seen earlier	c89b9ce7
2026-11-02 01:04:26	1546281	hm-activate-lars	no	pid seen earlier	c89b9ce7
2026-11-02 01:04:26	1546281	hm-activate-lars	no	pid seen earlier	c89b9ce7
2026-11-02 01:04:26	1546281	hm-activate-lars	no	pid seen earlier	c89b9ce7
2026-11-02 01:04:27	1547624	mount	yes	-	c89b9ce7
2026-11-02 01:04:27	1547624	mount	no	pid seen earlier	c89b9ce7
2026-11-02 01:04:28	1547636	opencloud	yes	-	c89b9ce7
2026-11-02 01:04:30	1547636	opencloud	no	pid seen earlier	c89b9ce7
2026-11-02 01:04:30	1547636	opencloud	no	pid seen earlier	c89b9ce7
2026-11-02 01:04:30	1547636	opencloud	no	pid seen earlier	c89b9ce7
2026-11-02 01:04:30	1547636	opencloud	no	pid seen earlier	c89b9ce7
2026-11-02 01:04:30	1547636	opencloud	no	pid seen earlier	c89b9ce7
2026-11-02 01:04:30	1547636	opencloud	no	pid seen earlier	c89b9ce7
2026-11-02 01:04:30	1547636	opencloud	no	pid seen earlier	c89b9ce7
2026-11-02 01:04:30	1547636	opencloud	no	pid seen earlier	c89b9ce7
2026-11-02 01:04:30	1547636	opencloud	no	pid seen earlier	c89b9ce7
2026-11-02 01:04:30	1547636	opencloud	no	pid seen earlier	c89b9ce7
2026-11-02 01:04:37	1550260	opencloud	yes	-	c89b9ce7
2026-11-02 01:04:37	1550260	opencloud	no	pid seen earlier	c89b9ce7
2026-11-02 01:04:37	1550260	opencloud	no	pid seen earlier	c89b9ce7
2026-11-02 01:04:44	1551390	opencloud	yes	-	c89b9ce7
2026-11-02 01:04:44	1551390	opencloud	no	pid seen earlier	c89b9ce7
2026-11-02 01:04:44	1551390	opencloud	no	pid seen earlier	c89b9ce7
2026-11-02 01:04:44	1551390	opencloud	no	pid seen earlier	c89b9ce7
2026-11-02 01:04:44	1551390	opencloud	no	pid seen earlier	c89b9ce7
2026-11-02 01:04:44	1551390	opencloud	no	pid seen earlier	c89b9ce7
2026-11-02 01:06:15	1597402	mount	yes	-	c89b9ce7
2026-11-02 01:06:15	1597402	mount	no	pid seen earlier	c89b9ce7
2026-11-02 01:07:40	1633318	mount	yes	-	c89b9ce7
2026-11-02 01:07:40	1633318	mount	no	pid seen earlier	c89b9ce7
2026-11-02 01:07:41	1633453	mount	yes	-	c89b9ce7
2026-11-02 01:09:43	1547397	bank-sync	yes	daemon first sighting (not a fresh allocation)	c89b9ce7
2026-11-02 01:09:43	1547397	bank-sync	no	pid seen earlier	c89b9ce7
2026-11-02 01:09:43	1547397	bank-sync	no	pid seen earlier	c89b9ce7
2026-11-02 01:09:43	1547397	bank-sync	no	pid seen earlier	c89b9ce7
2026-11-02 01:09:43	1547397	bank-sync	no	pid seen earlier	c89b9ce7
2026-11-02 01:09:43	1547397	bank-sync	no	pid seen earlier	c89b9ce7
2026-11-02 01:09:43	1547397	bank-sync	no	pid seen earlier	c89b9ce7
2026-11-02 01:09:43	1547397	bank-sync	no	pid seen earlier	c89b9ce7
2026-11-02 01:09:43	1547397	bank-sync	no	pid seen earlier	c89b9ce7
2026-11-02 01:27:02	2117368	llama-server	yes	-	f66864fb
2026-11-02 01:27:02	2117368	llama-server	no	pid seen earlier	f66864fb
2026-11-02 01:27:02	2117368	llama-server	no	pid seen earlier	f66864fb
2026-11-02 01:27:02	2117368	llama-server	no	pid seen earlier	f66864fb
2026-11-02 01:27:02	2117368	llama-server	no	pid seen earlier	f66864fb
2026-11-02 01:28:45	2166033	opencloud	yes	-	c89b9ce7
2026-11-02 01:31:15	2230341	opencloud	yes	-	c89b9ce7
2026-11-02 01:31:15	2230341	opencloud	no	pid seen earlier	c89b9ce7
2026-11-02 01:31:15	2230341	opencloud	no	pid seen earlier	c89b9ce7
2026-11-02 01:31:15	2230341	opencloud	no	pid seen earlier	c89b9ce7
2026-11-02 01:31:15	2230341	opencloud	no	pid seen earlier	c89b9ce7
2026-11-02 01:31:15	2230341	opencloud	no	pid seen earlier	c89b9ce7
2026-11-02 01:31:15	2230341	opencloud	no	pid seen earlier	c89b9ce7
2026-11-02 01:38:09	2391799	opencloud	yes	-	c63be469
2026-11-02 01:38:09	2391799	opencloud	no	pid seen earlier	c63be469
2026-11-02 01:38:09	2391799	opencloud	no	pid seen earlier	c63be469
2026-11-02 01:40:37	2449540	llama-server	yes	-	f66864fb
2026-11-02 01:40:38	2449540	llama-server	no	pid seen earlier	f66864fb
2026-11-02 01:40:40	2449540	llama-server	no	pid seen earlier	f66864fb
2026-11-02 01:40:40	2449540	llama-server	no	pid seen earlier	f66864fb
2026-11-02 01:40:40	2449540	llama-server	no	pid seen earlier	f66864fb
2026-11-02 01:43:44	2480960	memory-emergency-guard-check	yes	-	f66864fb
2026-11-02 01:45:42	2557014	memory-emergency-guard-check	yes	-	f66864fb
2026-11-02 01:48:29	2606542	memory-emergency-guard-check	yes	-	f66864fb
2026-11-02 01:50:51	2660099	memory-emergency-guard-check	yes	-	f66864fb
2026-11-02 01:50:51	2660099	memory-emergency-guard-check	no	pid seen earlier	f66864fb
2026-11-02 01:50:59	2676459	memory-emergency-guard-check	yes	-	f66864fb
2026-11-02 01:53:18	1546029	nsfw-server	yes	daemon first sighting (not a fresh allocation)	f66864fb
2026-11-02 01:53:30	1546029	nsfw-server	no	pid seen earlier	f66864fb
2026-11-02 01:53:39	2708378	memory-emergency-guard-check	yes	-	f66864fb
2026-11-02 01:53:39	1546029	nsfw-server	no	pid seen earlier	f66864fb
2026-11-02 01:53:48	1546029	nsfw-server	no	pid seen earlier	f66864fb
2026-11-02 01:53:50	1546029	nsfw-server	no	pid seen earlier	f66864fb
2026-11-02 01:54:07	1546029	nsfw-server	no	pid seen earlier	f66864fb
2026-11-02 01:54:18	1546029	nsfw-server	no	pid seen earlier	f66864fb
2026-11-02 01:54:20	1546029	nsfw-server	no	pid seen earlier	f66864fb
2026-11-02 02:01:23	1659008	gatus	no	pid seen earlier	f66864fb
2026-11-02 02:01:23	1659008	gatus	no	pid seen earlier	f66864fb
2026-11-02 02:01:55	1659008	gatus	no	pid seen earlier	f66864fb
2026-11-02 02:01:55	1659008	gatus	no	pid seen earlier	f66864fb
2026-11-02 02:02:18	1659008	gatus	no	pid seen earlier	f66864fb
2026-11-02 02:02:19	1659008	gatus	no	pid seen earlier	f66864fb
2026-11-02 02:03:03	1659008	gatus	no	pid seen earlier	f66864fb
2026-11-02 02:03:18	1659008	gatus	no	pid seen earlier	f66864fb
2026-11-02 02:03:51	1659008	gatus	no	pid seen earlier	f66864fb
2026-11-02 02:03:51	1659008	gatus	no	pid seen earlier	f66864fb
2026-11-02 02:03:55	1659008	gatus	no	pid seen earlier	f66864fb
2026-11-02 02:04:15	1659008	gatus	no	pid seen earlier	f66864fb
2026-11-02 02:04:52	1659008	gatus	no	pid seen earlier	f66864fb
2026-11-02 02:04:55	1659008	gatus	no	pid seen earlier	f66864fb
2026-11-02 02:05:15	1659008	gatus	no	pid seen earlier	f66864fb
2026-11-02 02:38:06	24301	cv	yes	daemon first sighting (not a fresh allocation)	792d95ca
2026-11-02 02:38:36	24301	cv	no	pid seen earlier	792d95ca
2026-11-02 02:38:45	24301	cv	no	pid seen earlier	792d95ca
2026-11-02 02:39:06	24301	cv	no	pid seen earlier	792d95ca
2026-11-02 02:39:36	24301	cv	no	pid seen earlier	792d95ca
2026-11-02 02:39:45	24301	cv	no	pid seen earlier	792d95ca
2026-11-02 02:39:51	24301	cv	no	pid seen earlier	792d95ca
2026-11-02 02:39:53	24301	cv	no	pid seen earlier	792d95ca
2026-11-02 02:39:55	24301	cv	no	pid seen earlier	792d95ca
2026-11-02 02:39:57	24301	cv	no	pid seen earlier	792d95ca
2026-11-02 02:39:59	24301	cv	no	pid seen earlier	792d95ca
2026-11-02 02:40:01	24301	cv	no	pid seen earlier	792d95ca
2026-11-02 02:40:03	24301	cv	no	pid seen earlier	792d95ca
2026-11-02 02:40:05	24301	cv	no	pid seen earlier	792d95ca
2026-11-02 02:40:06	24301	cv	no	pid seen earlier	792d95ca
2026-11-02 02:40:06	24301	cv	no	pid seen earlier	792d95ca
2026-11-02 02:40:06	24301	cv	no	pid seen earlier	792d95ca
2026-11-02 02:40:07	24301	cv	no	pid seen earlier	792d95ca
2026-11-02 02:40:09	24301	cv	no	pid seen earlier	792d95ca
2026-11-02 02:40:11	24301	cv	no	pid seen earlier	792d95ca
2026-11-02 02:40:13	24301	cv	no	pid seen earlier	792d95ca
2026-11-02 02:40:15	24301	cv	no	pid seen earlier	792d95ca
2026-11-02 02:40:36	24301	cv	no	pid seen earlier	792d95ca
2026-11-02 02:40:45	24301	cv	no	pid seen earlier	792d95ca
2026-11-02 02:41:06	24301	cv	no	pid seen earlier	792d95ca
2026-11-02 02:41:36	24301	cv	no	pid seen earlier	792d95ca
2026-11-02 02:41:45	24301	cv	no	pid seen earlier	792d95ca
2026-11-02 02:59:36	24301	cv	no	pid seen earlier	792d95ca
2026-11-02 02:59:45	24301	cv	no	pid seen earlier	792d95ca
2026-11-02 04:25:32	18778	bank-sync	yes	daemon first sighting (not a fresh allocation)	c89b9ce7
2026-11-02 04:25:32	18778	bank-sync	no	pid seen earlier	c89b9ce7
2026-11-02 04:25:32	18778	bank-sync	no	pid seen earlier	c89b9ce7
2026-11-02 04:25:32	18778	bank-sync	no	pid seen earlier	c89b9ce7
2026-11-02 04:25:32	18778	bank-sync	no	pid seen earlier	c89b9ce7
2026-11-02 04:25:32	18778	bank-sync	no	pid seen earlier	c89b9ce7
2026-11-02 04:25:33	18778	bank-sync	no	pid seen earlier	c89b9ce7
2026-11-02 04:25:33	18778	bank-sync	no	pid seen earlier	c89b9ce7
2026-11-02 04:25:33	18778	bank-sync	no	pid seen earlier	c89b9ce7
2026-11-02 04:25:33	18778	bank-sync	no	pid seen earlier	c89b9ce7
2026-11-02 04:25:33	18778	bank-sync	no	pid seen earlier	c89b9ce7
2026-11-02 04:25:33	18778	bank-sync	no	pid seen earlier	c89b9ce7
2026-11-02 07:42:42	1077	systemd-journald	yes	daemon first sighting (not a fresh allocation)	96c7c4de
2026-11-02 07:54:27	2041334	opencloud	yes	daemon first sighting (not a fresh allocation)	c63be469
2026-11-02 07:55:17	2041334	opencloud	no	pid seen earlier	c63be469
2026-11-02 07:55:17	2041334	opencloud	no	pid seen earlier	c63be469
2026-11-02 07:55:17	2041334	opencloud	no	pid seen earlier	c63be469
2026-11-02 08:03:13	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 08:06:11	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 08:10:39	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 08:10:41	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 08:17:57	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 08:19:32	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 08:23:38	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 08:25:59	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 08:31:38	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 08:37:11	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 08:37:46	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 08:39:42	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 08:40:19	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 08:43:36	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 09:01:47	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 09:03:13	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 09:04:37	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 09:05:51	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 09:07:23	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 09:49:36	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 10:05:45	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 10:11:42	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 10:16:01	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 10:16:18	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 10:16:19	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 10:17:33	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 10:18:05	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 10:24:07	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 10:24:11	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 10:36:13	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 10:36:16	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 10:37:29	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 10:53:16	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 11:21:32	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 11:21:34	1077	systemd-journald	no	pid seen earlier	96c7c4de
# WRAP 3: fresh pid fell from 2708378 (2026-11-02 01:53:39) to 82567 (2026-11-02 11:21:58); kernel PID counter wrapped in between
2026-11-02 11:21:58	82567	thermal-pstate-guard-check	yes	-	96c7c4de
2026-11-02 11:22:04	85038	thermal-pstate-guard-check	yes	-	96c7c4de
2026-11-02 11:22:14	94323	memory-emergency-guard-check	yes	-	96c7c4de
2026-11-02 11:22:17	109990	thermal-pstate-guard-check	yes	-	96c7c4de
2026-11-02 11:22:18	111499	thermal-pstate-guard-check	yes	-	96c7c4de
2026-11-02 11:23:04	130041	thermal-pstate-guard-check	yes	-	96c7c4de
2026-11-02 11:23:14	133987	thermal-pstate-guard-check	yes	-	96c7c4de
2026-11-02 11:24:33	145159	memory-emergency-guard-check	yes	-	96c7c4de
2026-11-02 11:24:33	157410	thermal-pstate-guard-check	yes	-	96c7c4de
2026-11-02 11:24:33	159769	thermal-pstate-guard-check	yes	-	96c7c4de
2026-11-02 11:25:19	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 11:25:25	177288	thermal-pstate-guard-check	yes	-	96c7c4de
2026-11-02 11:25:35	179065	thermal-pstate-guard-check	yes	-	96c7c4de
2026-11-02 11:25:40	2087351	gatus	yes	daemon first sighting (not a fresh allocation)	96c7c4de
2026-11-02 11:25:40	2087351	gatus	no	pid seen earlier	96c7c4de
2026-11-02 11:26:04	2087351	gatus	no	pid seen earlier	96c7c4de
2026-11-02 11:26:04	2087351	gatus	no	pid seen earlier	96c7c4de
2026-11-02 11:26:35	201109	thermal-pstate-guard-check	yes	-	96c7c4de
2026-11-02 11:26:45	205029	thermal-pstate-guard-check	yes	-	96c7c4de
2026-11-02 11:26:58	1962114	accounts-daemon	yes	daemon first sighting (not a fresh allocation)	96c7c4de
2026-11-02 11:26:58	2476434	crm-server	yes	daemon first sighting (not a fresh allocation)	96c7c4de
2026-11-02 11:26:58	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:26:58	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:26:58	302440	llama-server	yes	daemon first sighting (not a fresh allocation)	96c7c4de
2026-11-02 11:26:58	209778	memory-emergency-guard-check	yes	-	96c7c4de
2026-11-02 11:26:58	209778	memory-emergency-guard-check	no	pid seen earlier	96c7c4de
2026-11-02 11:26:58	2056	node_exporter	yes	daemon first sighting (not a fresh allocation)	96c7c4de
2026-11-02 11:26:59	26472	clickhouse-server	yes	daemon first sighting (not a fresh allocation)	96c7c4de
2026-11-02 11:26:59	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:26:59	17158	forgejo	yes	daemon first sighting (not a fresh allocation)	96c7c4de
2026-11-02 11:26:59	1685	server	yes	daemon first sighting (not a fresh allocation)	96c7c4de
2026-11-02 11:27:25	230111	memory-emergency-guard-check	yes	-	96c7c4de
2026-11-02 11:27:38	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 11:27:41	1077	systemd-journald	no	pid seen earlier	96c7c4de
2026-11-02 11:27:45	241959	thermal-pstate-guard-check	yes	-	96c7c4de
2026-11-02 11:27:55	248575	thermal-pstate-guard-check	yes	-	96c7c4de
2026-11-02 11:28:55	282014	thermal-pstate-guard-check	yes	-	96c7c4de
2026-11-02 11:29:05	284723	thermal-pstate-guard-check	yes	-	96c7c4de
2026-11-02 11:29:29	296068	memory-emergency-guard-check	yes	-	96c7c4de
2026-11-02 11:30:05	325967	thermal-pstate-guard-check	yes	-	96c7c4de
2026-11-02 11:30:15	334629	thermal-pstate-guard-check	yes	-	96c7c4de
2026-11-02 11:32:12	373061	thermal-pstate-guard-check	yes	-	96c7c4de
2026-11-02 11:32:12	375729	thermal-pstate-guard-check	yes	-	96c7c4de
2026-11-02 11:32:25	411806	thermal-pstate-guard-check	yes	-	96c7c4de
2026-11-02 11:32:35	413190	thermal-pstate-guard-check	yes	-	96c7c4de
2026-11-02 11:32:39	395050	memory-emergency-guard-check	yes	-	96c7c4de
2026-11-02 11:33:20	2087351	gatus	no	pid seen earlier	96c7c4de
2026-11-02 11:33:20	2087351	gatus	no	pid seen earlier	96c7c4de
2026-11-02 11:33:25	428027	sev1-bridge-check	yes	-	96c7c4de
2026-11-02 11:33:31	2087351	gatus	no	pid seen earlier	96c7c4de
2026-11-02 11:33:31	2087351	gatus	no	pid seen earlier	96c7c4de
2026-11-02 11:33:35	428970	sev1-bridge-check	yes	-	96c7c4de
2026-11-02 11:33:35	429044	thermal-pstate-guard-check	yes	-	96c7c4de
2026-11-02 11:33:35	429044	thermal-pstate-guard-check	no	pid seen earlier	96c7c4de
2026-11-02 11:33:39	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:33:45	430990	bun-memory-watchdog-check	yes	-	96c7c4de
2026-11-02 11:33:45	430990	bun-memory-watchdog-check	no	pid seen earlier	96c7c4de
2026-11-02 11:33:45	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:33:45	2087351	gatus	no	pid seen earlier	96c7c4de
2026-11-02 11:33:45	2087351	gatus	no	pid seen earlier	96c7c4de
2026-11-02 11:33:45	434918	sev1-bridge-check	yes	-	96c7c4de
2026-11-02 11:33:45	434978	thermal-pstate-guard-check	yes	-	96c7c4de
2026-11-02 11:33:47	129848	cv	yes	daemon first sighting (not a fresh allocation)	96c7c4de
2026-11-02 11:33:55	436711	sev1-bridge-check	yes	-	96c7c4de
2026-11-02 11:33:55	2325	systemd	no	systemd non-pid-1 process	96c7c4de
2026-11-02 11:33:55	2325	systemd	no	pid seen earlier	96c7c4de
2026-11-02 11:34:05	437496	sev1-bridge-check	yes	-	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	3093199	discordsync	yes	daemon first sighting (not a fresh allocation)	96c7c4de
2026-11-02 11:34:06	1545756	file-renamer	yes	daemon first sighting (not a fresh allocation)	96c7c4de
2026-11-02 11:34:06	3164855	file-renamer	yes	daemon first sighting (not a fresh allocation)	96c7c4de
2026-11-02 11:34:06	2056	node_exporter	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	2056	node_exporter	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	35118	signoz-wrapper	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	35118	signoz-wrapper	no	pid seen earlier	96c7c4de
2026-11-02 11:34:06	35118	signoz-wrapper	no	pid seen earlier	96c7c4de
2026-11-02 11:34:07	26472	clickhouse-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:07	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:07	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:07	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:07	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:07	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:07	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:07	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:07	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:07	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:07	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:07	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:07	2476434	crm-server	no	pid seen earlier	96c7c4de
2026-11-02 11:34:07	17158	forgejo	no	pid seen earlier	96c7c4de
2026-11-02 11:34:07	26472	clickhouse-server	no	pid seen earlier	c63be469
2026-11-02 11:34:07	2476434	crm-server	no	pid seen earlier	c63be469
2026-11-02 11:34:07	2476434	crm-server	no	pid seen earlier	c63be469
2026-11-02 11:34:07	2476434	crm-server	no	pid seen earlier	c63be469
2026-11-02 11:34:07	2476434	crm-server	no	pid seen earlier	c63be469
2026-11-02 11:34:07	2476434	crm-server	no	pid seen earlier	c63be469
2026-11-02 11:34:07	2476434	crm-server	no	pid seen earlier	c63be469
2026-11-02 11:34:07	2476434	crm-server	no	pid seen earlier	c63be469
2026-11-02 11:34:07	2476434	crm-server	no	pid seen earlier	c63be469
2026-11-02 11:34:07	2476434	crm-server	no	pid seen earlier	c63be469
2026-11-02 11:34:07	2476434	crm-server	no	pid seen earlier	c63be469
2026-11-02 11:34:07	17158	forgejo	no	pid seen earlier	c63be469
```
