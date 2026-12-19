# Runbook: docs/services/cvagent.md
# cvagent — keep the CV repo's code-derived evidence fresh (scan + mesh).
#
# Daily: scans the configured repositories with cvagent (event-sourced
# sqlite fact store under the operator's state dir) and exports the mesh
# artifacts into the CV checkout: the RFC 6902 variant patch
# data/cv/lars_artmann-en-cvagent.patch.json (renderable via
# `cv render --variant cvagent`) plus data/projects-v2/<slug>.md evidence
# pages. The repo's PMA auto-commit daemon picks the diff up and
# cv-server-content-sync ships it on the next deploy.
#
# DELEGATED 2026-11-08 (own-project upstreaming wave): the deployment
# contract lives upstream — inputs.cvagent.nixosModules.default gained the
# production shape (scan.repositories curated mode with per-repo tolerance,
# scan.aiModel/aiBaseUrl rendered config, scan.aiDailyFactCap spend gate,
# scan.timeoutStartSec, mesh.runWithScan combined unit; VM-tested in the
# cvagent repo's nixos-module check). The unit is cvagent-scan.service +
# cvagent-scan.timer (combined scan+mesh; no separate mesh unit/timer).
# SystemNix layers ONLY site specifics: the operator identity (runs as the
# primary user — writes the CV checkout and ~/.local/state, so home
# protection must not apply), the sops AI-key env file, ioTier, onFailure,
# the system-health row, and the fleet harden bound.
#
#   - AI extraction (owner decision 2026-11-04): one SAMPLED AI call per
#     repo per run (MaxCommitSample caps the prompt; 24 repos ≈ 24
#     calls/day on the GLM coding plan). Endpoint/model: glm-5.3-flash @
#     https://api.z.ai/api/coding/paas/v4 — the fleet-verified triple
#     (cv-agent runs it live since 2026-11-02, sops.nix). Key: hermes.yaml
#     glm_api_key exposed as cvagent_ai_api_key + the cvagent-env template.
#     AI failures fall back to rule-based extraction automatically
#     (extractor name recorded per fact).
#   - No HTTP endpoint on the SCAN unit: daemon-less-unit doctrine — failure
#     alerting rides OnFailure (Discord) + the system-health state metrics.
#   - Dashboard (owner directive 2026-11-10 "deploy the website on evo-x2"):
#     the upstream serve unit (cvagent.service, `cvagent serve`) is ON,
#     loopback-bound; the registry vHost cvagent.home.lan (protected layer,
#     oauth2-proxy for external, LAN bypass) fronts it — the journal-serve
#     posture for an UNAUTHENTICATED dashboard that names repositories,
#     file paths, and authors. Read-only by construction (upstream: GET-only
#     routes, no command dispatch), reads the same sqlite db the scan writes.
{ inputs, ... }: {
  flake.nixosModules.cvagent =
    {
      config,
      pkgs,
      lib,
      options,
      ...
    }:
    let
      cfg = config.services.cvagent;
      primaryUser = config.users.primaryUser or "lars";
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        serviceOneshotDefaults
        onFailure
        ioTier
        ports
        ;
    in
    {
      imports = [
        inputs.cvagent.nixosModules.default
        # Platform-truth catalog entry (ADR-008): unconditional — the dashboard
        # exists platform-wide even where serve is disabled. Declared in an
        # imports-position module WITHOUT reading `options` (infinite-recursion
        # trap, flake-check-proven 2026-09-23); the catalog OPTION comes from
        # nixosModules.catalog, auto-discovered with every module in this
        # directory, so a missing import fails LOUDLY at eval.
        {
          services.catalog.cvagent = {
            subdomain = "cvagent";
            port = ports.cvagent-dashboard;
            description = "Code-derived CV facts dashboard (read-only scan evidence)";
            healthPath = "/health";
          };
        }
      ];

      config = lib.mkIf cfg.enable (
        lib.mkMerge [
          {
            services.cvagent = {
              package = lib.mkDefault inputs.cvagent.packages.${pkgs.stdenv.hostPlatform.system}.default;

              # Operator identity (cv-profile-probe precedent): the scan reads
              # the whole projects tree and the mesh writes the CV checkout and
              # ~/.local/state — a system user with home protection cannot.
              user = lib.mkDefault primaryUser;
              group = "users";
              dataDir = "/home/${primaryUser}/.local/state/cvagent";

              # Dashboard ON (owner directive 2026-11-10): loopback bind, the
              # registry vHost (protected layer) fronts it. allowPublic stays
              # false — the binary refuses non-loopback without it, and the
              # vHost + forward-auth is the ONLY sanctioned exposure.
              serve = {
                enable = true;
                addr = "127.0.0.1:${toString ports.cvagent-dashboard}";
              };

              scan = {
                enable = true;
                # meta list --sort-by importance, owner directive 2026-11-04
                # ("all that changed, by importance"): importance >= 80, real code
                # checkouts; templates/forks and the CV export target itself
                # excluded. Order follows the meta ranking. buildflow (95) is NOT
                # here: meta lists it but no local checkout exists
                # (~/projects/buildflow missing, first cycle failed on stat —
                # 2026-11-05 08:40).
                repositories = [
                  "/home/lars/projects/go-composable-business-types" # 96
                  "/home/lars/projects/go-commit" # 95
                  "/home/lars/projects/ai-router-implementation" # 92
                  "/home/lars/projects/cmdguard" # 92
                  "/home/lars/projects/universal-workflow" # 92
                  "/home/lars/projects/timesheets" # 91
                  "/home/lars/projects/gogenfilter" # 90
                  "/home/lars/projects/SystemNix" # 90
                  "/home/lars/projects/erraudit" # 90
                  "/home/lars/projects/invoices" # 90
                  "/home/lars/projects/go-filewatcher" # 90
                  "/home/lars/projects/go-output" # 90
                  "/home/lars/projects/go-auto-upgrade" # 90
                  "/home/lars/projects/project-discovery-sdk" # 87
                  "/home/lars/projects/terraform-to-d2" # 85
                  "/home/lars/projects/terraform-diagrams-aggregator" # 85
                  "/home/lars/projects/md-go-validator" # 82
                  "/home/lars/projects/project-meta" # 80
                  "/home/lars/projects/go-business-rules" # 80
                  "/home/lars/projects/go-cqrs-lite" # 70
                  "/home/lars/projects/Code-To-CV-Agent"
                  "/home/lars/projects/go-aichat"
                  "/home/lars/projects/monitor365"
                  # Artmann-Minecraft org (2026-11-15): below the importance
                  # cutoff but owner-added for CV evidence — the 2018-2020
                  # game-server era (MINECRAFT-WORK-BREAKDOWN.md, 21-repo
                  # git/API mining) now has 7 standalone curated CV entries
                  # deduping the mesh. The 8 repos with CV stories only;
                  # teammate satellites and websites stay unscanned.
                  "/home/lars/projects/minecraft/DarkBedrock"
                  "/home/lars/projects/minecraft/GunGame"
                  "/home/lars/projects/minecraft/ServerCore"
                  "/home/lars/projects/minecraft/SpaceCloud"
                  "/home/lars/projects/minecraft/PlanetSystem"
                  "/home/lars/projects/minecraft/MC-Data"
                  "/home/lars/projects/minecraft/Dialogues"
                  "/home/lars/projects/minecraft/DarkBlocks"
                ];
                useAI = true;
                aiModel = "glm-5.3-flash";
                # Routed through the ai-meter proxy (2026-11-17, the queued
                # metering follow-up): path-based routing keeps the model
                # vocabulary identical, only the base URL changes. The real
                # zai key rides ai-meter's upstream copy; the unit env file
                # carries the runtime-minted CLIENT key instead.
                aiBaseUrl = "http://127.0.0.1:${toString ports.ai-meter}/v1/zai";
                # Owner credit ceiling (2026-11-05): one run-level gate. If today
                # already holds >= cap AI facts, the ENTIRE run goes rule-based —
                # spend is bounded even on manual triggers/double runs. Calls ≈
                # facts/20 and linear in credits, so a fact cap is a spend cap.
                # 31 repos since 2026-11-15 (23 + 8 minecraft-era): normal day
                # ≈ 620 AI facts (31 × ~20), so the cap moved 600 → 800; it
                # still trips on anomalies/double runs.
                aiDailyFactCap = 800;
                # Scan budget: 31 repos at ~2.5 min per repo WITH AI (live
                # 2026-11-05 02:1x battery: gogenfilter 926 commits → 28 AI
                # facts in 2.6 min; the 20min budget killed the run at repo
                # ~13/24, OnFailure paged). Sequential AI calls ≈ 80 min for
                # the full list — 110 min is the generous bound. Bulk work in
                # the 05:53 slot is off-peak by design (ioTier.background).
                timeoutStartSec = "110min";
                calendar = "*-*-* 05:53:00";
                randomizedDelaySec = 600;
              };

              mesh = {
                enable = true;
                # Combined unit (upstream mesh.runWithScan): scan + mesh in ONE
                # timer, ONE start budget, mesh failure fails the unit, per-repo
                # scan tolerance preserved.
                runWithScan = true;
                targetDir = "/home/lars/projects/CV";
                minConfidence = 0.6;
              };
            };

            systemd.services.cvagent-scan = {
              inherit onFailure;
              # Weak ordering on the metering chain (cv-server doctrine): a
              # dead ai-meter degrades AI extraction to rule-based, it never
              # blocks a scan. ai-meter-keys orders before ai-meter itself.
              wants = [
                "ai-meter-keys.service"
                "ai-meter.service"
              ];
              after = [
                "ai-meter-keys.service"
                "ai-meter.service"
              ];
              serviceConfig = lib.mkMerge [
                {
                  Environment = [ "HOME=/home/${primaryUser}" ];
                  # AI key: the ai-meter runtime mint (OPENAI_API_KEY), loaded
                  # OPTIONAL: a missing minted file (ai-meter-keys not yet run)
                  # must not fail the unit — AI extraction then falls back to
                  # rule-based per repo. The dash lives HERE, not in the typed
                  # scan.environmentFile option (nullOr path rejects the
                  # systemd "-prefix" — the 2026-11-17 15:04 placement broke
                  # every evo-x2 eval). mkForce beats the upstream module's
                  # plain optional-of-null rendering; the sops cvagent-env
                  # template stays declared but unconsumed (rotate/remove is
                  # an owner secrets decision).
                  EnvironmentFile = lib.mkForce [ "-/run/ai-meter-keys/cvagent.env" ];
                }
                # The export writes the CV checkout and the fact store under
                # /home, and scans read across the projects tree — the
                # cv-profile-probe precedent: home protection must not apply.
                # mkForce: the upstream scan unit sets ProtectHome=read-only
                # (plain priority beats mkDefault — registry CPUQuota trap).
                (harden {
                  ProtectHome = lib.mkForce false;
                  MemoryMax = lib.mkForce "512M";
                })
                (serviceOneshotDefaults { })
                ioTier.background
              ];
            };

            # Dashboard unit (upstream serve unit `cvagent`): fleet lifecycle +
            # hardening layer. ProtectHome=false is SAFE to set as a plain
            # attr inside harden because the upstream serve unit declares NO
            # ProtectHome (unlike the scan unit) — the db lives under /home and
            # only ReadWritePaths (upstream plain, = dataDir) needs access.
            # MemoryMax mkForce: the harden{} argument drives the derived
            # MemoryHigh watermark (llama-chat 410M-orphan class). 4G, not
            # 1G: the dashboard's working set is about 765 MB of heap plus a
            # 780 MB sqlite DB that its page render reads through the page
            # cache. At 1G (high watermark 819 MiB) the cgroup sat pinned at
            # the watermark and evicted the DB pages again and again (1.07M
            # high events and 314 GB swapped out in one 11.5 h boot), so
            # every dashboard request re-read the DB from disk and timed out
            # with a 500 (live 2026-11-25).
            systemd.services.cvagent = {
              inherit onFailure;
              serviceConfig = lib.mkMerge [
                (harden {
                  ProtectHome = false;
                  MemoryMax = lib.mkForce "4G";
                })
                (serviceDefaults { RestartSec = "10s"; })
                ioTier.background
              ];
            };

            # Daemon-less SCAN unit: no HTTP endpoint to probe, so monitoring is
            # OnFailure (Discord) + the system-health state metrics. The unit
            # name changed cvagent → cvagent-scan with the 2026-11-08 delegation.
            services.system-health.extraMonitoredServices = lib.mkAfter [
              "cvagent-scan"
            ];
          }

          # Service-integration registry entry (journal-serve posture): fans out
          # to the Caddy vHost (Layer 2 protected — the pages name repositories,
          # file paths, and authors), the Gatus checks, the homepage tile, and
          # the system-health monitored-unit row for the long-running dashboard.
          (lib.optionalAttrs (options ? services.integration) {
            services.integration = lib.mkIf cfg.enable {
              cvagent = {
                inherit (cfg)
                  enable
                  ;
                port = ports.cvagent-dashboard;
                subdomain = "cvagent";
                vHost.layer = "protected";
                monitored = true;
                checks = [
                  {
                    name = "cvagent Dashboard";
                    group = "Productivity";
                    url = "http://127.0.0.1:${toString ports.cvagent-dashboard}/";
                    interval = "60s";
                    conditions = [
                      "[STATUS] == 200"
                      "[RESPONSE_TIME] < 1000"
                      # Functional, not just liveness: the shared page shell
                      # (views/pages.templ footer) renders this sentence on
                      # EVERY page — an error shell would not.
                      "[BODY] == pat(*Nothing on this page mutates it.*)"
                    ];
                    alert = "cvagent dashboard down — the code-derived CV facts UI at cvagent.home.lan is unreachable. Check: systemctl status cvagent, journalctl -u cvagent -n 50.";
                  }
                  {
                    name = "cvagent Health";
                    group = "Productivity";
                    url = "http://127.0.0.1:${toString ports.cvagent-dashboard}/health";
                    interval = "60s";
                    conditions = [
                      # go-health aggregate: 200 pass/warn, 503 any check failed
                      # (git/sqlite/AI-key). Cached probe — fast.
                      "[STATUS] == 200"
                      "[RESPONSE_TIME] < 2000"
                    ];
                    alert = "cvagent health checks failing — git, the sqlite store, or the AI key is degraded (cvagent.home.lan). Check: cvagent health, systemctl status cvagent.";
                  }
                ];
                homepage = {
                  name = "CV Agent";
                  group = "Career & CRM";
                  description = "Code-derived CV facts — scanned repos, evidence, generated CV";
                  icon = "git.png";
                };
              };
            };
          })
        ]
      );
    };
}
