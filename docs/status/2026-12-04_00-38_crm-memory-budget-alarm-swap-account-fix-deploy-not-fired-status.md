# crm-alarm-memory-budget false alarm (swap account) fixed in tree — deploy NOT fired

**Report time:** 2026-12-04 00:38 CET. **HEAD at fix:** `111dab36c` (daemon commit of this change).
**Ask (T67):** the unit has failed every 10 min since 2026-12-02 16:51 ("heap ping-ponging through zram").

**Root cause:** the alarm compared the CUMULATIVE `pswpin+pswpout` count (178,610 pages at 33 h uptime)
against the fixed `SWAP_PAGES_ALARM = 10000`; on this box the kernel parks the unit's cold pages in zram
with zero cgroup pressure, so the count grows ~1.5 pages/s forever and crossed 10,000 ~2 h after every
start. The budget was never implicated: `MemoryMax` 10G / `MemoryHigh` 8G, `MemoryPeak` 3.38G (2.35x the
1.44G ledger), `memory.events high 0`, window IO 0.1 MB/s — the log's FIX line ("raise MemoryMax") was
the script's canned text printed for every branch, a red herring.

**Fix (`modules/nixos/services/crm.nix` only, in tree, NOT deployed):** swap check → per-window swap RATE
(`SWAP_RATE_ALARM_PAGES_PER_SECOND = 1000`; comment arithmetic: healthy ~1.5 pages/s measured 12-03,
thrash ~34k pages/s measured 11-29), state file now also stores `swap_pages`; old-shape state → one
skipped window. Branch-specific FIX line (budget green → chase a re-read/rebuild loop, not size).
`PEAK_PER_LEDGER` 2.5 → 3.0 per the standing instruction in the stability.md deploy row (CV-replay heap
= 2.7x ledger); need 4.31G vs the 8G high — budget branch verdict unchanged.

**Validation:** `nix-instantiate --parse` OK; `nix fmt --` no churn; extracted script run 3x against the
LIVE cgroup: first-run PASS rc0, healthy 1.5 pages/s PASS rc0, 1332 pages/s ALARM rc2 with the new FIX
line; toplevel eval rc 0 from a detached worktree at `111dab36c` (shared-tree attempt died rc=102, the
documented parallel-session churn class; all eval guards green at the pinned rev).

**Deploy NOT fired** — the owner runs `nix run .#deploy`; until then the alarm unit keeps failing every
10 min (the deployed binary still holds the old cumulative check). It is failing, not silenced: it
re-alarms on a real thrash (memory.high events, budget line, rate).

**Follow-ups:** stability.md deploy row got an UPDATE 2026-12-04 (this fix rides that deploy). No new
TODO row — deliberately: the existing deploy-pending row owns delivery + verification. CRM-repo
`docs/ops/ALARMS.md` needs no edit (its swap-storm entry is already rate-based).
