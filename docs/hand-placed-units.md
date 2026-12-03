# Hand-placed systemd user units (intentional — NOT declared in SystemNix)

Recorded 2026-12-03; **re-check before the next switch** (states below are point-in-time).
These four user units are hand-placed regular files under `/home/lars/.config/systemd/user/`
(NOT home-manager store links) with ZERO `.nix` declarations in this repo (grep
`nextd|gdd-crtsh|hunter-drain` over `*.nix` = no hits, verified 2026-12-03). They are
intentional. Do NOT add module declarations while the hand-placed files remain: a later
switch would collide with the live files. Migration = declare + delete the hand file in one
deploy. No `.path`/`.socket` companions exist for any of them.

- **nextd.service** (service; no timer) — `/home/lars/.config/systemd/user/nextd.service`
  Purpose: nextd dispatch queue daemon (single-writer lease surface). enabled, active (running).
  Declaration needs: ExecStart `%h/.local/bin/nextd serve` (binary itself is hand-placed at
  `/home/lars/.local/bin/nextd`, not a store path), Type=notify, WatchdogSec=60,
  Restart=on-failure RestartSec=5, Nice=5, PATH env override, WantedBy=default.target, no env files.
- **nextd-refresh.service + nextd-refresh.timer** — `/home/lars/.config/systemd/user/nextd-refresh.service`,
  `/home/lars/.config/systemd/user/nextd-refresh.timer`
  Purpose: nextd queue refresh tick (asks the daemon to sweep now). service static
  (Requires=nextd.service, inactive between ticks), timer enabled + active (waiting).
  Declaration needs: oneshot ExecStart `%h/.local/bin/nextd trigger --by systemd-timer`,
  Requires/After nextd.service, no env files; timer OnCalendar `*:0/15`, RandomizedDelaySec=60, Persistent=true.
- **gdd-crtsh.service + gdd-crtsh.timer** — `/home/lars/.config/systemd/user/gdd-crtsh.service`,
  `/home/lars/.config/systemd/user/gdd-crtsh.timer`
  Purpose: gdd: daily crt.sh harvest (.de fallback inputs, rate-limit guarded). service static,
  timer enabled + active (waiting); service FAILED on its last run (exit 1, 2026-12-03 04:48:43 CET —
  fix lives in the google-domain-detector repo, not here).
  Declaration needs: oneshot ExecStart `/home/lars/projects/google-domain-detector/scripts/crtsh-daily.sh de`,
  WorkingDirectory `/home/lars/projects/google-domain-detector`, no env files; timer OnCalendar
  `*-*-* 04:37:00`, RandomizedDelaySec=20m, Persistent=true.
- **hunter-drain.service + hunter-drain.timer** — `/home/lars/.config/systemd/user/hunter-drain.service`,
  `/home/lars/.config/systemd/user/hunter-drain.timer`
  Purpose: Kith CRM: hunter.io sweep drain (journal queue + budget-aware verification spend).
  service static (inactive between runs), timer enabled + active (waiting).
  Declaration needs: oneshot ExecStart `/usr/bin/env python3 /home/lars/projects/crm/scripts/hunter-sweep.py drain`,
  no WorkingDirectory, no env files; timer OnCalendar `*-*-* 06:15:00`, Persistent=true (no randomization).
