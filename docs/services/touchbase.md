# touchbase (outbound touchpoints: occasions, gated letters staged as Pingen drafts)

**In tree since 2026-12-25, enabled on evo-x2 as a dry run (`services.touchbase.dryRun = true`, the module's default); live since generation 1091 (switched 2026-12-26 16:27; its first run logged the dry run at the gate and a boot scan that planned nothing), and unarmed until the owner fills the secret file.** `touchbase` (github:LarsArtmann/touchbase, private) keeps people, their occasions and every letter as one event-sourced store under `/var/lib/touchbase`. Each day it plans a touchpoint per occasion (a birthday, a keep-in-touch cadence), passes each through a gate (budget, cadence, a verified address), researches the person and drafts the letter with the local brain through ai-meter, renders a print-ready PDF and uploads it to Pingen as a draft. It never sends: a letter leaves Pingen only by a hand there, and `tp-mailed` records that it was sent. There is no page and no listener; the daemon is driven by its CLI (`touchbase <verb>`).

## How it works

| Unit                                 | What it does                                                                                                                                                                                                                                                                                                                                                                                                                                               |
| ------------------------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `touchbase.service`                  | The daemon (`Type=simple`, the service account `touchbase`): a boot catch-up scan, then the 06:00 timer, until interrupted. The store is `/var/lib/touchbase/touchbase.db` (`TOUCHBASE_DB`); rendered letters and Pingen manifests go under `/var/lib/touchbase/staging`. Upstream's sandbox (`ProtectSystem=strict`, `ProtectHome`, `MemoryDenyWriteExecute`, two `ReadWritePaths`) and the tree's (`harden`, a 512M memory cap, the background I/O tier) |
| the arming gate                      | `ExecCondition` of that unit, `touchbase-arming-gate <dry run: 0 or 1> <secret file or -> <AI key file or ->`. A dry run starts unconditionally. An armed unit starts only when both files hold no empty value and no `PLACEHOLDER`; otherwise it is skipped: inactive, `Result=exec-condition`, no restart, no failure toast, and the journal names every missing key and the steps to arm                                                                |
| `touchbase-backup.service`, `.timer` | The nightly copy of the store onto the pool through the shared online-backup script (sqlite `.backup`, then `quick_check`): `/mnt/pool/backups/touchbase/touchbase-db-<date>.sqlite`, 14 days, 02:20 with up to 3 minutes of delay, and ten minutes after a boot. It runs as `touchbase`, the store's owner                                                                                                                                                |
| `touchbase-backup-dir.service`       | Creates the pool directory for the service account before the first copy                                                                                                                                                                                                                                                                                                                                                                                   |
| `ai-meter-keys.service`              | The proxy's mint: writes `TOUCHBASE_AI_API_KEY` into `/run/ai-meter-keys/touchbase.env` (0400, `touchbase`) at boot and at a deploy                                                                                                                                                                                                                                                                                                                        |
| `sops.templates.touchbase-env`       | `/run/secrets/rendered/touchbase-env` (0400, `touchbase`): the sender block and the three Pingen credentials, rendered from `platforms/nixos/secrets/touchbase.yaml`. The daemon's `EnvironmentFile`, read with the minted key file                                                                                                                                                                                                                        |

The ladder, one decision per step:

- **Dry run (the state of the tree).** `--dry-run`: no researcher, drafter or upload is built. The daemon plans, gates and holds at `gate_passed`; nothing reads the sender, a credential or the network.
- **Armed.** `services.touchbase.dryRun = false`: the gate lets the unit start only with the five values of the secret file and the AI key in place.
- **Armed without the local brain** would hold at the gate exactly like the dry run (upstream: "no LLM configured - research and drafting are disabled"). That is why the AI key is part of the gate: a host without ai-meter can never arm.

The sender block is never typed into Nix. The repository is public and a unit file is world-readable, so upstream's `senderName` and `senderLines` carry placeholders that nothing reads, the unit's `environment` is replaced as a whole (`lib.mkForce`), and the daemon takes `TOUCHBASE_SENDER_NAME` and `TOUCHBASE_SENDER_LINES` from the secret file. `TOUCHBASE_SENDER_LINES` is one comma-separated line, the form the daemon splits: an environment file holds one value per line, so a postal address cannot be stored with line breaks there.

### To arm it

1. Fill the five keys of `platforms/nixos/secrets/touchbase.yaml` in the sops editor. A value on a command line lands in the shell history and in the sudo journal ([docs/agents/secrets.md](../agents/secrets.md)).

   ```bash
   SOPS_AGE_KEY=$(sudo cat /etc/ssh/ssh_host_ed25519_key | ssh-to-age -private-key) \
     sops platforms/nixos/secrets/touchbase.yaml
   ```

   | Key                                | What it holds                                                                             |
   | ---------------------------------- | ----------------------------------------------------------------------------------------- |
   | `touchbase_sender_name`            | Who signs the letters (`TOUCHBASE_SENDER_NAME`)                                           |
   | `touchbase_sender_lines`           | The postal block of the letterhead as one comma-separated line (`TOUCHBASE_SENDER_LINES`) |
   | `touchbase_pingen_client_id`       | The Pingen API application (`PINGEN2_CLIENT_ID`)                                          |
   | `touchbase_pingen_client_secret`   | Its secret (`PINGEN2_CLIENT_SECRET`)                                                      |
   | `touchbase_pingen_organisation_id` | The Pingen organisation the drafts go to (`PINGEN2_ORGANISATION_ID`)                      |

2. Put people in the store, if there are none yet. `import-bn` reads an export of [business-networking](business-networking.md), `import-vcf` a vCard file. A letter needs a recorded address (`address-record`) that was confirmed (`address-verify`): the last gate fact. `person-gate <id>` shows which facts hold for one person.
3. Set `services.touchbase.dryRun = false;` in `platforms/nixos/system/configuration.nix` (one line) and commit.
4. Deploy. The template renders from the filled file, the mint writes the key, the gate passes: `journalctl -u touchbase.service` prints `touchbase: armed, the secret file and the AI key are in place`.
5. Watch the first armed day. Upstream's own words (README, 2026-12-22): "Nothing has touched a real credential, a real LLM, or the real Pingen." `tp-list` shows what was planned, `tp-show <id>` a letter and the id of its Pingen draft. Nothing is sent by the daemon at any step.

## Integration surfaces

| Surface          | Where                                                                                                                                                                                            | Notes                                                                                                                                                                                 |
| ---------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| flake inputs     | `flake.nix`: `touchbase` and `pingen-spike`, both `git+ssh://git@github.com/LarsArtmann/<name>?ref=refs/heads/master`                                                                            | master-tracking floats, never pinned (owner-pin doctrine): a broken tip is fixed upstream                                                                                             |
| packages         | `inputs.touchbase.packages.<system>.default` (the CLI and the daemon), `inputs.pingen-spike.packages.<system>.default` (the upload CLI); `touchbase` on the PATH through `lib/lars-packages.nix` | both are named by store path on the unit: the PATH of a unit is not the system's                                                                                                      |
| module           | `modules/nixos/services/touchbase.nix`, a thin layer over `inputs.touchbase.nixosModules.default` (enabled in `configuration.nix`)                                                               | upstream owns `services.touchbase.{enable,package,pingenCli,dryRun,senderName,senderLines,stagingDir,pollSeconds,environmentFile}`; this tree adds `services.touchbase.backup.enable` |
| port             | none                                                                                                                                                                                             | the daemon listens nowhere                                                                                                                                                            |
| vHost, DNS, tile | none: the registry entry sets `vHost.layer = "none"` and `monitored = true`                                                                                                                      | the daemon is one of system-health's monitored services (state, restart and crash-loop metrics)                                                                                       |
| Gatus            | "Backup Freshness: touchbase", from the registry's backup row (25 hours)                                                                                                                         | no page check: the daemon listens nowhere                                                                                                                                             |
| catalog          | `services.catalog.touchbase`                                                                                                                                                                     | platform truth (ADR-008)                                                                                                                                                              |
| secrets          | `platforms/nixos/secrets/touchbase.yaml` (five keys, `PLACEHOLDER` until filled) and the template `touchbase-env` in `modules/nixos/services/sops.nix`                                           | owned by the service account; a change restarts the daemon                                                                                                                            |
| AI               | the ai-meter client `touchbase` (`envKey` `TOUCHBASE_AI_API_KEY`), the route `http://127.0.0.1:<ai-meter>/v1/llama-chat`, the model `services.llama-chat.alias`                                  | every call is metered per client; the key is minted at run time and never enters the store                                                                                            |
| backup           | `touchbase-backup` (02:20) to `/mnt/pool/backups/touchbase`, 14 days; the directory is one of the extra paths of `restic-app-dumps`                                                              | the copy skips cleanly while no store exists ([docs/agents/storage.md](../agents/storage.md))                                                                                         |
| I/O tier         | `touchbase-backup-dir` in the allow list of `modules/nixos/services/io-tier-coverage-audit.nix`                                                                                                  | the leaf creator runs in the background tier                                                                                                                                          |
| guards           | `checks.x86_64-linux.touchbase-units` and `touchbase-cli`                                                                                                                                        | the unit contract of the host and the flags of the package                                                                                                                            |
| tests            | `tests/test-touchbase.nix` (the resolved shape, the gate against fixture files) and `tests/test-touchbase-vm.nix` (two VMs: a dry run and an armed host)                                         | the VM test is what found the staging directory (below)                                                                                                                               |

## Ops

```bash
# the daemon and where it stands on the ladder
systemctl status touchbase.service
journalctl -u touchbase.service -n 40 --no-pager
systemctl cat touchbase.service | grep -E 'ExecCondition|ExecStart'

# the store, read as the service account (the directory is 0700)
T=$(systemctl show -p ExecStart --value touchbase.service | sed -n 's/.*path=\([^ ;]*\).*/\1/p')
sudo runuser -u touchbase -- "$T" --db /var/lib/touchbase/touchbase.db person-list
sudo runuser -u touchbase -- "$T" --db /var/lib/touchbase/touchbase.db tp-list
sudo runuser -u touchbase -- "$T" --db /var/lib/touchbase/touchbase.db budget

# the gate by hand, with the two files the unit reads
G=$(systemctl show -p ExecCondition --value touchbase.service | sed -n 's/.*path=\([^ ;]*\).*/\1/p')
sudo runuser -u touchbase -- "$G" 1 /run/secrets/rendered/touchbase-env /run/ai-meter-keys/touchbase.env

# the nightly copy by hand, and what it left
sudo systemctl start touchbase-backup.service
sudo ls -la /mnt/pool/backups/touchbase/
```

- **Armed, and `inactive` with `Result=exec-condition`**: the gate skipped the unit on purpose. `journalctl -u touchbase.service` names the key that is empty or still a `PLACEHOLDER`, or the file that is unreadable. This is not a failure: no toast, no restart loop.
- **The unit is skipped although everything is in place, and the journal says `Failed to set up mount namespacing`**: a `ReadWritePaths` entry did not exist at the start. Upstream names the staging directory and creates nothing before the unit; the layer makes it a state directory (`StateDirectory = [ "touchbase" "touchbase/staging" ]`). systemd reads a failing namespace of `ExecCondition` as a condition that was not met, so the unit goes inactive and stays there. The VM test found this on 2026-12-25, before the first deploy.
- **`does not exist yet` in the copy's journal**: there is no store, because the daemon has not run yet (skipped, or the first night of a dry run). The copy ends cleanly and leaves nothing; there is nothing to restore.
- **A wrong sender on a letter**: the value comes from the sops file alone. Fix the key and deploy: the template restarts the daemon with it. A draft already uploaded to Pingen keeps what it was given.
- **A person who must never be written to again**: `person-suppress <id>` opts them out of all contact and beats every other rule.
- **The copy must stay the store's owner's**: as root it cannot write the sidecars a closed write-ahead-log database needs, and it leaves root-owned sidecars the daemon cannot write (2026-12-15, `home-assistant-backup`). The module asserts it at eval.
- **The build fails on a vendor hash mismatch** (`got: sha256-…` for the touchbase or the pingen-spike FOD): an upstream commit changed `go.mod` or `go.sum` without re-deriving its hash file. The fix belongs upstream: commit it, push, re-float the input.
- **A broken upstream tip** (owner-pin doctrine: the input is never pinned): fix it in the repository, push, and re-float.
