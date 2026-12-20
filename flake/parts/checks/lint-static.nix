# Static-analysis checks: Nix linters (statix, deadnix), module-shape and
# dead-guard lints, gatus config lints, SigNoz query lint, binary-coverage
# lint + selftest (shared binaryCoverageScanner), gitleaks/lock-audit
# selftests, chown-vs-bind audit. Split out of flake.nix 2026-10-08.
{ inputs, root, ... }:
{
  perSystem =
    {
      pkgs,
      lib,
      ...
    }:
    {
      checks =
        let
          # Unit scripts must EXEC every binary they use from the unit's
          # own PATH (runtimeInputs / path / an absolute store ref). A
          # binary provided only by the ambient profile is exit-127 under
          # harden{}'s restricted PATH — or a PHANTOM GREEN when the miss
          # lands inside an `if` condition. Both classes hit LIVE:
          #   awk without gawk:
          #     - btrfs-verify-pool-backups (2026-08-18): awk missing from
          #       the unit path made the device-stats branch silently skip
          #     - btrfs-balance-{metadata,data} (2026-08-31): awk missing
          #       from runtimeInputs — exit 127 on every run for a week
          #       while root chunk-unalloc sat CRITICAL (the ENOSPC
          #       prevention layer fully dead)
          #   `#!/usr/bin/env python3` without pkgs.python3:
          #     - systemd-timer-monitor: exit 127, env: 'python3': No such
          #       file or directory (documented gotcha)
          # v0 is FILE-scoped: the provider must appear anywhere in the
          # same file (runtimeInputs, path, or ${pkgs.X}/bin ref). Extend
          # ONLY with rows backed by a real incident — a false positive
          # here blocks every deploy through pre-commit + CI.
          # Match on the BASENAME, never on the path value: lib.hasSuffix
          # coerces its argument to a string, and coercing a path is
          # add-to-store — which fails "name contains illegal character"
          # for any filename the store cannot name. The darwin
          # sublime-text assets carry spaces ("Default (OSX).sublime-keymap"),
          # so every platforms/-walking lint died at EVAL the moment they
          # landed (2026-12-07). baseNameOf does not copy.
          nameHasSuffix = suffix: f: lib.hasSuffix suffix (builtins.baseNameOf f);

          binaryCoverageScanner = pkgs.writeShellScript "binary-coverage-scan" ''
            # usage: binary-coverage-scan <tree>... — exit 1 on provider gaps
            fail=0
            noncomments() { grep -vE '^[[:space:]]*#($|[^!])' "$1" | grep -vE '^[[:space:]]*(description|name)\s*=' || true; }
            for tree in "$@"; do
              for f in $(find "$tree" -type f -name '*.nix' | sort); do
                # awk → gawk|busybox (provider grep runs on the RAW file, so a `# awk` note alone never satisfies it... actually it DOES — v0 accepts any mention; comments-stripped only gates the USAGE side)
                if noncomments "$f" | grep -qw awk && ! grep -qwE 'gawk|busybox' "$f"; then
                  echo "FAIL: $f execs 'awk' but never mentions gawk/busybox in runtimeInputs/path."
                  echo "  Incidents: btrfs-verify-pool-backups phantom green (2026-08-18);"
                  echo "  btrfs-balance-* exit 127 for a week (2026-08-31). Add pkgs.gawk."
                  fail=1
                fi
                # python3 → pkgs.python3 (SHEBANGS COUNT: the timer-monitor incident WAS a shebang)
                if { noncomments "$f" | grep -qw python3 || grep -qE '^#!.*python3' "$f"; } \
                   && ! grep -qE 'pkgs\.python3|python3Full|python3\.interpreter|python3Packages\.python|writePython3|/bin/python' "$f"; then
                  echo "FAIL: $f uses python3 but never provides it (pkgs.python3 in runtimeInputs/path)."
                  echo "  Incident: systemd-timer-monitor exit 127 — env: 'python3': No such file."
                  fail=1
                fi
              done
            done
            exit "$fail"
          '';
        in
        {
          statix =
            pkgs.runCommand "statix-check"
              {
                nativeBuildInputs = [ pkgs.statix ];
              }
              ''
                cd ${root}
                statix check -o errfmt . 2>&1 | grep -v ':E:0:' | tee $out || true
                if statix check -o errfmt . 2>&1 | grep -v ':E:0:' | grep -q '.'; then
                  exit 1
                fi
                exit 0
              '';

          deadnix =
            pkgs.runCommand "deadnix-check"
              {
                nativeBuildInputs = [ pkgs.deadnix ];
              }
              ''
                cd ${root}
                deadnix --fail --no-lambda-pattern-names . 2>&1 | tee $out
              '';

          # Gatus pat() uses GLOB, not regex. Chars ? and + have
          # different meanings in glob (? = single-char wildcard) vs
          # regex (? = optional quantifier), causing silent false
          # negatives in health checks. { is allowed — Prometheus
          # labels use {label="value"} syntax.
          # Scope: ALL auto-discovered module files, not just
          # gatus-config.nix — since the services.integration registry
          # (2026-09-14), gatus endpoint conditions are authored in the
          # OWNING service modules (entry checks / extraEndpoints), and
          # pat() anywhere crosses the same Nix→YAML→Go glob layers.
          # The method lint stays gatus-config-scoped: mkHttpCheck and
          # the registry checks submodule expose no method field, so
          # method = "..." outside gatus-config.nix is not a gatus value.
          gatus-pattern-lint =
            let
              gatusFiles = lib.filter (nameHasSuffix ".nix") (
                lib.filesystem.listFilesRecursive (root + "/modules/nixos")
              );
            in
            pkgs.runCommand "gatus-pattern-lint" { } ''
              files="${lib.concatStringsSep " " gatusFiles}"
              for f in $files; do
                if grep -v '^[[:space:]]*#' "$f" | grep -nE 'pat\(.*[?+]'; then
                  echo "FAIL: Gatus pat() patterns contain regex-only chars (? or +) in $f."
                  echo "Gatus pat() uses GLOB, not regex."
                  echo "  ? = single-char wildcard (NOT optional quantifier)"
                  echo "  + = literal character (NOT one-or-more quantifier)"
                  exit 1
                fi
                # pat() globs the WHOLE /metrics body, HELP comments included: an
                # asserted-1 condition pat(*<metric> 1*) silently matches the metric's
                # own "# HELP <metric> 1 if ..." comment and stays green at ANY value
                # (phantom green, live on buildcache/pool/lan-nic/signoz 2026-08-22).
                # Asserted-0 conditions are unaffected ("0 otherwise" never contains
                # "<metric> 0" as a substring). Use the anchored form instead.
                if grep -v '^[[:space:]]*#' "$f" | grep -nE 'pat\(\*[a-z_0-9]+ 1\*\)'; then
                  echo "FAIL: bare pat(*<metric> 1*) conditions match the metric's own HELP comment (in $f)."
                  echo "Use:  [BODY] != pat(*<metric> 0\\n*)  +  [BODY] == pat(*\\n<metric> *)"
                  echo "NOTE: the \\n must reach gatus as a REAL newline (nix \"\\n\" string) — a literal"
                  echo "backslash-n is filepath.Match's ESCAPE for a literal 'n' and can never match"
                  echo "(2026-08-22 bug: 7 deployed checks permanently red from exactly this)."
                  echo "Incident: 2026-08-22 DAS USB drop (buildcache/pool stayed green through a live outage) — docs/status/2026-08-22_01-46_das-usb-drop-gatus-phantom-green-fix.md"
                  exit 1
                fi
                # Escape-sequence trap: in a double-quoted nix string the source
                # bytes backslash-backslash-n evaluate to a LITERAL backslash + 'n'.
                # gatus 5.36.0 pattern.Match delegates to filepath.Match, which
                # treats '\' as an escape for the next character — so the glob
                # "\\n" matches only the letter 'n' and the condition can NEVER
                # match a real /metrics body (permanently red, zero diagnostics;
                # 7 checks were live-broken by this on 2026-08-22). The anchored
                # form needs the REAL newline: single-backslash \n in the nix
                # source (gatus-config.nix anchored conditions are the reference).
                if grep -v '^[[:space:]]*#' "$f" | grep -nE 'pat\(.*\\\\n'; then
                  echo "FAIL: pat() contains a literal backslash-n (nix source \"\\\\n\") in $f."
                  echo "filepath.Match treats '\\' as an ESCAPE, so this glob matches only the letter 'n'"
                  echo "and the condition can never match a real body. Write the newline as single-"
                  echo "backslash \"\\n\" in the double-quoted nix string — see gatus-config.nix anchored forms."
                  exit 1
                fi
              done
              # HTTP method tokens are case-SENSITIVE end to end (RFC 9110):
              # gatus passes the configured method through verbatim and Go's
              # ServeMux matches method tokens case-sensitively — a lowercase
              # "post" 405s against a POST-registered route while an
              # unauthenticated 401 probe CANNOT catch it (auth middleware
              # runs before routing). Live incident: papdashboard /api/ingest
              # 405'd 1076× before a journal 200 proved the fix (2026-08-18).
              if grep -v '^[[:space:]]*#' ${root}/modules/nixos/services/gatus-config.nix | grep -nE 'method = "[a-z]+"'; then
                echo "FAIL: lowercase HTTP method value in gatus-config.nix."
                echo "Method tokens are matched case-sensitively (RFC 9110 + Go ServeMux);"
                echo "'post' 405s against POST-registered routes and 401 probes cannot detect it."
                echo "Use uppercase: method = \"POST\"."
                exit 1
              fi
              touch $out
            '';

          # The 2026-09-29 gatus config-panic incident: an alert
          # description containing `\"` (mount_point="/") made gatus
          # 5.36.0 panic AT STARTUP ("alert description must not have
          # \" or \") — crash-looping the whole monitoring stack while
          # every restart fired a notify-failure@ critical popup
          # (~5s cycle, unsuppressible by DMS DND). Source-level lints
          # cannot see the RENDERED config (descriptions are composed
          # across registry modules), so this check runs the REAL gatus
          # binary's `validate` against the exact yaml the evo-x2 unit
          # loads. NOTE: `gatus validate` also tries to open its sqlite
          # DB AFTER validation — that panic (exit 2, "unable to open
          # database file") is EXPECTED in the sandbox and deliberately
          # ignored; the pass condition is the "Validated N endpoints"
          # line plus absence of "error parsing config". Do not set
          # GATUS_LOG_LEVEL=WARN here — the endpoint-count line is INFO.
          gatus-config-parse =
            let
              sys = inputs.self.nixosConfigurations.evo-x2;
              configFile = sys.config.services.gatus.configFile;
              gatus = sys.config.services.gatus.package;
              relayEnabled = sys.config.services.gatus-alert-relay.enable or false;
              relayPort = toString (sys.config.services.gatus-alert-relay.port or 9411);
            in
            pkgs.runCommand "gatus-config-parse-check" { nativeBuildInputs = [ gatus ]; } ''
              GATUS_OIDC_CLIENT_SECRET=check-dummy GATUS_CONFIG_PATH=${configFile} \
                gatus validate > validate.log 2>&1 || true
              if grep -q 'error parsing config' validate.log; then
                echo "FAIL: gatus rejected the rendered config (alert descriptions must not contain quote or backslash):"
                cat validate.log
                exit 1
              fi
              if ! grep -qE 'Validated [0-9]+ endpoints' validate.log; then
                echo "FAIL: no endpoint-validation line — validate never completed config validation:"
                cat validate.log
                exit 1
              fi
              ${lib.optionalString relayEnabled ''
                # T-007 regression guard: the relay gate is on the Discord path
                # only while gatus actually points at it — a reverted
                # webhook-url silently bypasses every suppression rule.
                if ! grep -q "webhook-url: http://127.0.0.1:${relayPort}/hook" ${configFile}; then
                  echo "FAIL: gatus-alert-relay is enabled but the rendered gatus config does not point its Discord webhook at the relay:"
                  grep -n "webhook-url" ${configFile} || echo "(no webhook-url line at all)"
                  exit 1
                fi
              ''}
              echo "OK: gatus validated the rendered config:"
              grep -E 'Validated [0-9]+ endpoints' validate.log | head -1
              cp validate.log $out
            '';

          # Auto-discovered modules under modules/nixos/{services,desktop}/
          # are flake-parts wrappers: filename -> flake.nixosModules.<filename>.
          # A bare NixOS module evaluates its let-bindings in the WRONG
          # context and contributes NOTHING to hosts — no options, no
          # assertions, silently (2026-08-31 live: signoz-coverage shipped
          # bare; every nix command failed until a concurrent session
          # wrapped it, commit d7237d6c).
          module-shape-lint = pkgs.runCommand "module-shape-lint" { } ''
            fail=0
            for dir in ${root}/modules/nixos/services ${root}/modules/nixos/desktop; do
              for f in "$dir"/*.nix; do
                [ -e "$f" ] || continue
                base=$(basename "$f")
                case "$base" in _*) continue ;; esac
                name="''${base%.nix}"
                # Anchor on the ` =` of the declaration: a bare \b word
                # boundary accepts RENAMED keys too (negative-test-lints
                # caught it: `flake.nixosModules.caddy-mutant =` satisfied
                # the `caddy\b` grep — hyphen is a boundary).
                if ! grep -q "flake\.nixosModules\.''${name}[[:space:]]*=" "$f"; then
                  echo "FAIL: $base does not declare flake.nixosModules.''${name}"
                  echo "  Auto-discovered modules MUST be flake-parts wrappers; a bare NixOS"
                  echo "  module here evaluates silently and contributes NOTHING to hosts."
                  echo "  Shape: { flake.nixosModules.<filename> = { config, lib, pkgs, ... }: { ... }; }"
                  fail=1
                fi
              done
            done
            [ "$fail" -eq 0 ] || exit 1
            touch $out
          '';

          # with-pkgs lint (2026-10-14): `with pkgs;` hides missing attrs —
          # an identifier absent from pkgs falls through to the enclosing
          # scope (module args, let bindings) and resolves to something
          # ELSE, or worse silently shadows (docs/agents/nix-flakes.md
          # convention: explicit `pkgs.` prefixes). The sweep of 2026-10-14
          # removed all 29 module/platform sites; this lint keeps the class
          # from regrowing. Scope: modules/ + platforms/ (the config
          # surfaces where shadow risk is real). flake/parts devshell/
          # selftest `with pkgs;` list literals are out of scope. Exempt a
          # deliberate use with `# with-pkgs-ok` on the line.
          with-pkgs-lint =
            let
              lintFiles = builtins.filter (nameHasSuffix ".nix") (
                lib.filesystem.listFilesRecursive (root + "/modules")
                ++ lib.filesystem.listFilesRecursive (root + "/platforms")
              );
            in
            pkgs.runCommand "with-pkgs-lint" { } ''
              fail=0
              for f in ${lib.concatStringsSep " " lintFiles}; do
                hits=$(grep -nE '\bwith pkgs(\.lib)?;' "$f" | grep -v '# with-pkgs-ok' | grep -vE '^[0-9]+:[[:space:]]*#' || true)
                if [ -n "$hits" ]; then
                  echo "FAIL: $f uses 'with pkgs;' — explicit pkgs. prefixes required:"
                  echo "$hits" | sed 's/^/    /'
                  echo "  Why: with-pkgs hides missing attrs (fall-through to enclosing"
                  echo "  scope) and breaks greppability. Convention: docs/agents/nix-flakes.md."
                  echo "  Deliberate exception: annotate the line with # with-pkgs-ok."
                  fail=1
                fi
              done
              [ "$fail" -eq 0 ] || exit 1
              touch $out
            '';

          # Dead-guard lint (2026-09-15): writeShellApplication runs
          # errexit+pipefail, so `VAR=$(cmd)` WITHOUT `|| true` EXITS the
          # script when cmd fails — any `[ -z "$VAR" ]` degraded-path
          # guard below is unreachable (live class: website-deploy-monitor
          # failed the unit on every network transient and disk-growth-check
          # 226'd for days, both because the guard could never run).
          # Detection: assignment via command substitution with no
          # `|| true|:|echo|printf|exit` anywhere in the substitution span,
          # followed within 8 lines by a -z/-n guard on the same variable.
          # Exempt a deliberate shape with `# dead-guard-ok` on the line.
          # Heuristic (line-based over .nix sources, not a shell parser):
          # `local x=$(...)` and `[ "$x" = ... ]` guard forms are out of
          # scope for v1 — the fleet sweep validated the FP rate on the
          # real tree.
          dead-guard-lint =
            let
              lintFiles = builtins.filter (nameHasSuffix ".nix") (
                lib.filesystem.listFilesRecursive (root + "/modules")
                ++ lib.filesystem.listFilesRecursive (root + "/platforms")
                ++ lib.filesystem.listFilesRecursive (root + "/lib")
              );
            in
            pkgs.runCommand "dead-guard-lint" { } ''
              fail=0
              for f in ${lib.concatStringsSep " " lintFiles}; do
                awk '
                  { lines[NR] = $0 }
                  END {
                    bad = 0
                    for (lnIdx = 1; lnIdx <= NR; lnIdx++) {
                      line = lines[lnIdx]
                      if (line ~ /# dead-guard-ok/) continue
                      if (match(line, /^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*=[[:space:]]*\$\(/)) {
                        # `$((` opens ARITHMETIC expansion, not a command
                        # substitution — `n=$((n + 1))` cannot fail the
                        # capture the way `n=$(cmd)` can (llama-rag
                        # leaked-instance counter, 2026-09-19 FP).
                        if (substr(line, RSTART + RLENGTH, 1) == "(") continue
                        varName = line
                        sub(/^[[:space:]]*/, "", varName)
                        sub(/=[[:space:]]*\$\(.*/, "", varName)
                        depth = 0
                        protected = 0
                        endIdx = lnIdx
                        for (endIdx = lnIdx; endIdx <= NR; endIdx++) {
                          cur = lines[endIdx]
                          # Protection = the failure path is HANDLED inline:
                          # `|| true`/`:`/degraded echo, a rescue
                          # reassignment like `|| val=0`, or the
                          # `VAR=$(cmd) && …` idiom (errexit does not fire
                          # on the left operand of &&/|| — signoz TTL
                          # retry loop shape).
                          if (cur ~ /\|\|[[:space:]]+(true|:|echo|printf|exit|return|break|continue)/) protected = 1
                          if (cur ~ /\|\|[[:space:]]*[A-Za-z_][A-Za-z0-9_]*=/) protected = 1
                          if (cur ~ /\|\|[[:space:]]*\{/) protected = 1
                          if (cur ~ /\)[[:space:]]*&&/) protected = 1
                          lineLen = length(cur)
                          for (charIdx = 1; charIdx <= lineLen; charIdx++) {
                            chr = substr(cur, charIdx, 1)
                            if (chr == "(") depth++
                            else if (chr == ")") depth--
                          }
                          if (depth <= 0) break
                        }
                        if (protected) continue
                        windowEnd = endIdx + 8
                        if (windowEnd > NR) windowEnd = NR
                        for (guardIdx = endIdx + 1; guardIdx <= windowEnd; guardIdx++) {
                          gl = lines[guardIdx]
                          if (index(gl, "-z \"$" varName "\"") || index(gl, "-n \"$" varName "\"") || index(gl, "-z \"''${" varName "}") || index(gl, "-n \"''${" varName "}")) {
                            print FILENAME ":" lnIdx ": DEAD GUARD: " varName "=$(...) lacks `|| true` — under errexit the failed capture exits before the [ -z \"$" varName "\" ] guard at line " guardIdx " can run. Add `|| true` (deliberate degradation) or `# dead-guard-ok`."
                            bad = 1
                            break
                          }
                        }
                      }
                    }
                    if (bad) exit 1
                  }
                ' "$f" || fail=1
              done
              if [ "$fail" -ne 0 ]; then
                echo "FAIL: dead-guard-lint found unreachable degraded-path guards — fix the captures above"
                exit 1
              fi
              touch $out
            '';

          # Unit-glob journal queries (2026-11-26): `journalctl -u 'x@*.service'`
          # adds no index match, so journalctl reads for a minute or more on
          # every call whatever its window, and it returned no line at all in
          # the units that used it. The two llama idle checks ran one every 5
          # minutes (one run read 72 GB of journal). Lifecycle lines are
          # indexed by message id:
          # modules/nixos/services/_llama-idle-activity.nix is the helper.
          # Detection: a `-u`/`--unit` argument of a journalctl call that
          # carries a glob character. A string opened by a message helper
          # (`report_fail "… (journalctl -u 'x*' …)"`, `echo`, `warn`) is
          # text for a human and is skipped; any other quoted command counts.
          # Exempt a deliberate shape with `# journal-glob-ok` on the line.
          # Heuristic (line-based, fields split on whitespace, not a shell
          # parser). The negative-test harness is not scanned: it carries the
          # shape as fixture words by design.
          journal-glob-lint =
            let
              lintFiles =
                builtins.filter
                  (f: (nameHasSuffix ".nix" f || nameHasSuffix ".sh" f) && baseNameOf f != "negative-test-lints.sh")
                  (
                    lib.filesystem.listFilesRecursive (root + "/modules")
                    ++ lib.filesystem.listFilesRecursive (root + "/platforms")
                    ++ lib.filesystem.listFilesRecursive (root + "/lib")
                    ++ lib.filesystem.listFilesRecursive (root + "/scripts")
                  );
            in
            pkgs.runCommand "journal-glob-lint" { } ''
              fail=0
              for f in ${lib.concatStringsSep " " lintFiles}; do
                awk '
                  index($0, "# journal-glob-ok") { next }
                  index($0, "journalctl") == 0 { next }
                  {
                    line = $0
                    dq = sprintf("%c", 34)
                    len = length(line)
                    i = 1
                    needNext = 0
                    while (i <= len) {
                      while (i <= len && substr(line, i, 1) ~ /[[:space:]]/) i++
                      if (i > len) break
                      start = i
                      while (i <= len && substr(line, i, 1) !~ /[[:space:]]/) i++
                      field = substr(line, start, i - start)
                      quotes = 0
                      for (k = 1; k < start; k++) if (substr(line, k, 1) == dq) quotes++
                      if (quotes % 2 != 0) {
                        # inside a double-quoted string: text when a message
                        # helper opened it, a quoted command otherwise
                        q = start - 1
                        while (q > 0 && substr(line, q, 1) != dq) q--
                        before = substr(line, 1, q - 1)
                        if (before ~ /(^|[;&|({[:space:]])(echo|printf|say|warn|die|log_error|report_fail|report_pass|report_warn|report_skip)[[:space:]]*$/) continue
                      }
                      pat = ""
                      if (needNext) {
                        if (substr(field, 1, 1) != "-") pat = field
                        needNext = 0
                      } else if (field == "-u" || field == "--unit") {
                        needNext = 1
                      } else if (substr(field, 1, 2) == "-u") {
                        pat = substr(field, 3)
                      } else if (index(field, "--unit=") == 1) {
                        pat = substr(field, 8)
                      }
                      if (pat != "" && (index(pat, "*") > 0 || index(pat, "?") > 0 || index(pat, "[") > 0)) {
                        print FILENAME ":" FNR ": JOURNAL GLOB: unit pattern " pat " in a journalctl -u call reads the whole journal on every run and matches nothing inside a sandboxed unit. Match indexed fields instead (modules/nixos/services/_llama-idle-activity.nix), or mark the line # journal-glob-ok."
                        bad = 1
                      }
                    }
                  }
                  END { if (bad) exit 1 }
                ' "$f" || fail=1
              done
              if [ "$fail" -ne 0 ]; then
                echo "FAIL: journal-glob-lint found unit-glob journal queries — fix the lines above"
                exit 1
              fi
              touch $out
            '';

          # Textfile-emission guard: a metric echo line without a VALUE
          # makes the node exporter reject the WHOLE .prom file — one
          # value-less line darked all 38 system_* metrics and blocked
          # every deploy (2026-09-02). Fail-level (baseline zero
          # findings at introduction): a snake_case token as the ONLY
          # quoted argument to echo/printf is the value-less shape;
          # append `# emission-ok` to exempt a deliberate one.
          textfile-emission-lint = pkgs.runCommand "textfile-emission-lint" { } ''
            fail=0
            for dir in ${root}/modules/nixos/services ${root}/modules/nixos/desktop; do
              for f in "$dir"/*.nix; do
                [ -e "$f" ] || continue
                while IFS= read -r line; do
                  echo "$line" | grep -q 'emission-ok' && continue
                  echo "FAIL: $(basename "$f"): value-less metric echo (node exporter rejects the whole .prom):"
                  echo "  $line"
                  fail=1
                done < <(grep -nE 'echo[[:space:]]+"[a-z][a-z0-9]*(_[a-z0-9]+)+"[[:space:]]*(>>|>[^>]|[[:space:]]*$)' "$f" || true)
              done
            done
            [ "$fail" -eq 0 ] || exit 1
            touch $out
          '';

          # SigNoz alert rules (_signoz-alerts.nix) + dashboards query the
          # OTel-collector-backed metrics store, which has DIFFERENT label
          # and naming semantics than a plain Prometheus:
          #   1. The prometheus receiver stores the scrape job as the
          #      resource attribute service.name — NO series ever carries a
          #      `job` label, so any `job=` matcher is a permanent
          #      phantom-green (6 rules were silently dead for months;
          #      fixed 2026-08-27 — see
          #      docs/status/2026-08-27_15-50_signoz-phantom-alert-purge-6-dead-rules-fixed.md).
          #   2. Histogram/summary suffixes are stored DOTTED
          #      (`metric.sum`, not `metric_sum`) — the underscore form has
          #      zero series; query via {__name__="metric.suffix"}.
          #   3. `up{service_name=...}` goes STALE mid-outage (the labeled
          #      series disappears when the scrape target fails), so a bare
          #      selector never fires — wrap in count(...) or vector(0).
          #   4. Known-dead metric names (verified 0 series in the store).
          signoz-query-lint =
            let
              alerts = root + "/modules/nixos/services/_signoz-alerts.nix";
              dashboards = root + "/modules/nixos/services/dashboards";
              # Store-verified 0-series names (clickhouse-client probe of
              # signoz_metrics.distributed_time_series_v4). 2026-10-18
              # store-truth sweep: the DOTTED forms are the phantoms for
              # standalone counters/gauges — ai-meter and forgejo emit
              # `x_sum`/`x_count` as type Sum/Gauge, and the receiver
              # stores those verbatim UNDERSCORE. Dotting applies to
              # histogram FAMILIES only (caddy/dnsblockd class); see
              # docs/agents/monitoring.md "exporter names vs store names".
              deadMetrics = [
                "node_amdgpu_gpu_temp_celsius"
                "ai_meter_ttft_seconds.sum"
                "ai_meter_ttft_seconds.count"
                "system_forgejo_mirror_sync_stale.count"
                # Dead LEGACY schema tables, not just dead metric names
                # (2026-11-09 live probe: 0 rows, nothing writes either, no
                # materialized view targets them — time_series_v4 replaced
                # v2 wholesale in the metrics-schema migration). Any
                # panel/rule still keying on the v2 table name is a phantom
                # by construction; the 2026-11-09 sweep found zero live
                # references, this list keeps it that way.
                "time_series_v2"
                "distributed_time_series_v2"
              ];
              # Store-verified LIVE underscore names (the same sweep):
              # standalone counters/gauges that trap 2 must NOT flag —
              # the dotted "correction" of these is itself the phantom
              # (the 2026-10-17 regression this allowlist closes).
              underscoreLive = [
                "ai_meter_ttft_seconds_sum"
                "ai_meter_ttft_seconds_count"
                "ai_meter_request_seconds_sum"
                "ai_meter_request_seconds_count"
                # ai-meter admission wait is a client-side sum/count pair
                # exported by the proxy itself (the ai-meter repository, internal/meter/metrics.go,
                # `admissionWait` / `admissionWaited`), not a histogram
                # family: live :8108/metrics 2026-11-25 carries
                # `# TYPE ai_meter_admission_wait_seconds_sum counter`.
                "ai_meter_admission_wait_seconds_sum"
                "ai_meter_admission_wait_seconds_count"
                "system_forgejo_mirror_sync_stale_count"
              ];
              # The dashboard rules (lib/signoz-dashboard-lint.nix) are pure
              # functions of the JSON files, so they are evaluated once here
              # and the script below prints what they found.
              dashboardFindings =
                let
                  lint = import (root + "/lib/signoz-dashboard-lint.nix") { inherit (pkgs) lib; };
                in
                lint.findings dashboards
                # The ai-meter dashboard ships from the ai-meter input now
                # (no file in the local dashboards dir), but the document
                # evo-x2 provisions is still ours to lint: the host-rendered
                # spec, with the input template's queries spliced in.
                ++ (lint.validateDashboard "ai-meter.json (rendered)" (
                  builtins.fromJSON (
                    builtins.readFile inputs.self.nixosConfigurations.evo-x2.config.services.ai-meter.dashboard
                  )
                ));
              reportDashboards =
                if dashboardFindings == [ ] then
                  ""
                else
                  lib.concatStringsSep "\n" (
                    [
                      ''echo "FAIL: ${toString (lib.length dashboardFindings)} dashboard finding(s); the SigNoz v2 API or the provisioner rejects each of them (rules: lib/signoz-dashboard-lint.nix):"''
                    ]
                    ++ map (finding: ''printf '%s\n' ${lib.escapeShellArg "FAIL: ${finding}"}'') dashboardFindings
                    ++ [ "fail=1" ]
                  );
            in
            pkgs.runCommand "signoz-query-lint"
              {
                # extensible blocklist of metrics verified to have 0 series;
                # verify additions via
                #   clickhouse-client --query "SELECT count() FROM signoz_metrics.distributed_time_series_v4 WHERE metric_name='X'"
                metrics = toString deadMetrics;
                allowNames = toString underscoreLive;
              }
              ''
                fail=0
                # An empty blocklist makes trap 4's `for m in $metrics`
                # silently skip (empty-var for-list = zero iterations, even
                # without nullglob) — an emptied deadMetrics list must fail
                # LOUD, not phantom-green.
                if [ -z "$metrics" ]; then
                echo "FAIL: dead-metrics blocklist is empty — trap 4 would be a phantom green."
                exit 1
                fi
                # NOTE: stdenv setup.sh enables `shopt -s nullglob` — an
                  # unquoted `$strip` command-string variable would have its
                  # glob-bearing words (the quoted grep pattern) silently
                  # DELETED, turning every trap below phantom-green. Command
                  # indirection MUST use function definitions (quotes parse
                  # at definition time), never variable expansion.
                  scan() { # scan <label> <files...>
                    label="$1"; shift
                    for f in "$@"; do
                      case "$f" in
                        *.nix)
                          stream() { grep -v '^[[:space:]]*#' "$1"; }
                          ;;
                        *)
                          stream() { cat "$1"; }
                          ;;
                      esac

                      # 1. job= label matchers never match anything
                      if stream "$f" | grep -nE '\bjob[[:space:]]*=[[:space:]]*["~]' >lint_hits; then
                        echo "FAIL [$label] $f: job= label matcher — no series carries a job label."
                        echo "  The OTel prometheus receiver stores the scrape job as resource attr"
                        echo "  service.name. Use node_systemd_unit_state{name=\"X.service\",state=\"active\"}"
                        echo "  for liveness, or count(up{service_name=\"X\"}) or vector(0) for scrape health."
                        sed 's/^/    /' lint_hits
                        fail=1
                      fi

                      # 2. underscore histogram/summary suffixes are stored DOTTED
                      # (googleapis exemption: GCP-native metric names like
                      # storage.googleapis.com/storage/v2/total_count END in
                      # _count by GCP convention — not Prometheus histogram
                      # components; the [._] form covers the dotted store
                      # spelling (2026-11-12 gcp.json rewrite) and the legacy
                      # underscore spelling; underscoreLive exemption:
                      # store-verified standalone counters/gauges stored
                      # verbatim — dotting them is the 2026-10-17 regression
                      # class).
                      strip_allow() {
                        if [ -n "$allowNames" ]; then
                          grep -vE "\b$(echo "$allowNames" | tr ' ' '|')\b"
                        else
                          cat
                        fi
                      }
                      if stream "$f" | grep -nE '[a-z_0-9]+_(sum|count|bucket)\b' | grep -vE 'googleapis[._]com' | strip_allow >lint_hits; then
                        echo "FAIL [$label] $f: underscore histogram suffix (metric_sum/_count/_bucket)."
                        echo "  SigNoz stores suffixes DOTTED for histogram FAMILIES: metric.sum,"
                        echo "  metric.count, metric.bucket. A STANDALONE counter/gauge ending in"
                        echo "  _sum/_count is stored verbatim — verify against the store before"
                        echo "  dotting (clickhouse probe; see docs/agents/monitoring.md)."
                        echo "  The underscore form matches zero series (caddy/dns dashboards 2026-08-27)."
                        echo "  Query as {__name__=\"metric.suffix\"} instead."
                        sed 's/^/    /' lint_hits
                        fail=1
                      fi

                      # 3. up{service_name=...} goes STALE mid-outage without a vector(0) fallback
                      if stream "$f" | grep -nE 'up\{[^}]*service_name' | grep -vE '(or vector\(0\)|absent\()' >lint_hits; then
                        echo "FAIL [$label] $f: bare up{service_name=...} selector."
                        echo "  On scrape FAILURE the receiver emits a bare-label up=0 series and the"
                        echo "  labeled series goes stale — the selector returns nothing exactly when"
                        echo "  it should fire (dnsblockd :9090 wedge, 2026-08-27)."
                        echo "  Use: count(up{service_name=\"X\"}) or vector(0)"
                        sed 's/^/    /' lint_hits
                        fail=1
                      fi

                      # 4. known-dead metric names (dots escaped: a dotted dead
                      # name must not silently match lookalike tokens)
                      for m in $metrics; do
                        esc_m=$(printf '%s' "$m" | sed 's/\./\\./g')
                        if stream "$f" | grep -nE "\b$esc_m\b" >lint_hits; then
                          echo "FAIL [$label] $f: dead metric '$m' (verified 0 series in the store)."
                          sed 's/^/    /' lint_hits
                          fail=1
                        fi
                      done
                    done
                    rm -f lint_hits
                    return 0
                  }

                  scan alerts ${alerts}
                  scan dashboards ${dashboards}/*.json

                  # 5. Dashboard rules, evaluated above and printed
                  # here: layout geometry and overlap in
                  # EVERY layout, resolvable and unique panel
                  # references, no orphan panels, one query
                  # per panel, the query kinds each panel
                  # kind accepts, known unit ids, and the
                  # server-default keys the provisioner's
                  # unchanged-check needs. Each rule was
                  # learned from a deploy-time 400 or a
                  # live render (2026-09-16 overview overlap;
                  # the 2026-11-25 ai-meter rewrite).
                  ${reportDashboards}

                  [ "$fail" -eq 0 ] || exit 1
                  touch $out
              '';

          # signoz-dashboard-lint selftest (2026-11-25): proves each rule of
          # lib/signoz-dashboard-lint.nix fails on its incident shape and
          # stays quiet on valid dashboards. Mirrors the lock-audit-selftest
          # pattern: pure-Nix fixtures evaluated at CHECK EVAL time, bash only
          # asserts the precomputed verdicts.
          signoz-dashboard-lint-selftest =
            let
              lint = import (root + "/lib/signoz-dashboard-lint.nix") { inherit (pkgs) lib; };
              ref = key: "#/spec/panels/" + key;
              item = x: y: width: height: key: {
                inherit
                  x
                  y
                  width
                  height
                  ;
                content."$ref" = ref key;
              };
              grid = items: {
                kind = "Grid";
                spec.items = items;
              };
              panel = plugin: queries: {
                display.name = "P";
                inherit plugin queries;
              };
              promqlQuery = {
                kind = "time_series";
                spec = {
                  name = "A";
                  plugin = {
                    kind = "signoz/PromQLQuery";
                    spec = {
                      name = "A";
                      query = "up";
                    };
                  };
                };
              };
              compositeOf = subs: {
                kind = "scalar";
                spec = {
                  name = "Q";
                  plugin = {
                    kind = "signoz/CompositeQuery";
                    spec.queries = subs;
                  };
                };
              };
              chart =
                unit:
                panel {
                  kind = "signoz/TimeSeriesPanel";
                  spec.formatting.unit = unit;
                  spec.chartAppearance.spanGaps = {
                    fillOnlyBelow = true;
                    fillLessThan = "15m";
                  };
                } [ promqlQuery ];
              # The same chart with another gap setting (a `//` on the panel would
              # replace the whole plugin).
              chartWithGaps =
                unit: fillOnlyBelow: fillLessThan:
                panel {
                  kind = "signoz/TimeSeriesPanel";
                  spec.formatting.unit = unit;
                  spec.chartAppearance.spanGaps = {
                    inherit
                      fillOnlyBelow
                      fillLessThan
                      ;
                  };
                } [ promqlQuery ];
              # A dashboard of one section. `panels` maps a key to a panel
              # spec; the file wraps each as { kind = "Panel"; spec = ... }.
              doc = panels: items: {
                name = "systemnix-fixture";
                spec = {
                  display.name = "Fixture";
                  variables = [ ];
                  panels = lib.mapAttrs (_: spec: {
                    kind = "Panel";
                    inherit spec;
                  }) panels;
                  layouts = [ (grid items) ];
                  duration = "";
                  refreshInterval = "";
                  links = [ ];
                };
              };
              one = unit: doc { p = chart unit; } [ (item 0 0 12 4 "p") ];
              sections =
                panels: layouts:
                (doc panels [ ])
                // {
                  spec = (doc panels [ ]).spec // {
                    inherit layouts;
                  };
                };
              findings = dashboard: lint.validateDashboard "fixture.json" dashboard;
              clean = dashboard: findings dashboard == [ ];
              flagged = dashboard: marker: lib.any (lib.hasInfix marker) (findings dashboard);
              without =
                dashboard: names:
                dashboard
                // {
                  spec = removeAttrs dashboard.spec names;
                };
              legs = {
                clean = clean (one "percent");
                universalUnit = clean (one "{count}");
                runtimeUnit = clean (one "suffix:USD/h");
                unknownUnit = flagged (one "{percent}") "unit id '{percent}' is unknown";
                unknownColumnUnit = flagged (doc {
                  p = panel {
                    kind = "signoz/TablePanel";
                    spec.formatting.columnUnits.A = "req";
                  } [ ];
                } [ (item 0 0 12 4 "p") ]) "unit id 'req' of column 'A' is unknown";
                numberWithoutUnit = flagged (doc {
                  p = panel {
                    kind = "signoz/NumberPanel";
                    spec = { };
                  } [ promqlQuery ];
                } [ (item 0 0 12 4 "p") ]) "unit id '' is unknown";
                # the first section is sound; the overlap sits in the second
                secondSectionOverlap = flagged (sections
                  {
                    p = chart "percent";
                    q = chart "percent";
                    r = chart "percent";
                  }
                  [
                    (grid [ (item 0 0 12 4 "p") ])
                    (grid [
                      (item 0 0 6 4 "q")
                      (item 3 0 6 4 "r")
                    ])
                  ]
                ) "dashboard layout overlap";
                overflow = flagged (doc { p = chart "percent"; } [ (item 11 0 2 4 "p") ]) "exceeds grid width 12";
                negativeY = flagged (doc { p = chart "percent"; } [
                  (item 0 (-1) 12 4 "p")
                ]) "y must not be negative";
                danglingReference = flagged (doc { p = chart "percent"; } [
                  (item 0 0 12 4 "nope")
                ]) "references unknown panel 'nope'";
                placedTwice = flagged (sections { p = chart "percent"; } [
                  (grid [ (item 0 0 12 4 "p") ])
                  (grid [ (item 0 4 12 4 "p") ])
                ]) "panel 'p' is placed 2 times";
                orphanPanel = flagged (doc {
                  p = chart "percent";
                  q = chart "percent";
                } [ (item 0 0 12 4 "p") ]) "panel 'q' is placed in no layout";
                twoQueries = flagged (doc {
                  p =
                    panel
                      {
                        kind = "signoz/TimeSeriesPanel";
                        spec.formatting.unit = "percent";
                      }
                      [
                        promqlQuery
                        promqlQuery
                      ];
                } [ (item 0 0 12 4 "p") ]) "must have one query, found 2";
                tableWithPromql = flagged (doc
                  {
                    p = panel {
                      kind = "signoz/TablePanel";
                      spec = { };
                    } [ promqlQuery ];
                  }
                  [ (item 0 0 12 4 "p") ]
                ) "query kind 'signoz/PromQLQuery' is not supported by panel kind 'signoz/TablePanel'";
                pieWithCompositePromql = flagged (doc
                  {
                    p =
                      panel
                        {
                          kind = "signoz/PieChartPanel";
                          spec.formatting.unit = "{count}";
                        }
                        [
                          (compositeOf [
                            {
                              type = "promql";
                              spec.query = "up";
                            }
                          ])
                        ];
                  }
                  [ (item 0 0 12 4 "p") ]
                ) "composite sub-query type 'promql' is not supported by panel kind 'signoz/PieChartPanel'";
                tableWithCompositeBuilder = clean (
                  doc {
                    p =
                      panel
                        {
                          kind = "signoz/TablePanel";
                          spec = { };
                        }
                        [
                          (compositeOf [
                            {
                              type = "builder_query";
                              spec.name = "A";
                            }
                            {
                              type = "builder_formula";
                              spec.name = "F";
                            }
                          ])
                        ];
                  } [ (item 0 0 12 4 "p") ]
                );
                textPanelWithQuery = flagged (doc {
                  p = panel {
                    kind = "signoz/TextPanel";
                    spec = { };
                  } [ promqlQuery ];
                } [ (item 0 0 12 4 "p") ]) "renders without a query";
                textPanelWithoutQuery = clean (
                  doc {
                    p = panel {
                      kind = "signoz/TextPanel";
                      spec = { };
                    } [ ];
                  } [ (item 0 0 12 4 "p") ]
                );
                unknownPanelKind = flagged (doc {
                  p = panel {
                    kind = "signoz/PanelFromTheFuture";
                    spec = { };
                  } [ promqlQuery ];
                } [ (item 0 0 12 4 "p") ]) "unknown panel kind";
                missingServerDefaults = flagged (without (one "percent") [
                  "duration"
                  "links"
                ]) "spec is missing duration links";
                missingVariables = flagged (
                  (one "percent")
                  // {
                    spec = (one "percent").spec // {
                      variables = null;
                    };
                  }
                ) "spec.variables is required";
                # A tile two columns wide shows 17 characters of its title.
                narrowTileTitleFits = clean (
                  doc {
                    p = (chart "percent") // {
                      display.name = "abcdefghijklmnopq";
                    };
                  } [ (item 0 0 2 4 "p") ]
                );
                narrowTileTitleCut = flagged (doc {
                  p = (chart "percent") // {
                    display.name = "abcdefghijklmnopqrs";
                  };
                } [ (item 0 0 2 4 "p") ]) "the header cuts it with an ellipsis past 17";
                wideTileTitleLong = clean (
                  doc {
                    p = (chart "percent") // {
                      display.name = "a title that is far longer than twenty-two characters";
                    };
                  } [ (item 0 0 6 4 "p") ]
                );
                # A line chart joins whatever two points it has: the chart default
                # spans every gap and drew an hour-long ramp where a model had no
                # calls (ai-meter, 2026-11-28). Threshold mode breaks the line.
                lineChartSpansEveryGap = flagged (doc {
                  p = chartWithGaps "percent" false "";
                } [ (item 0 0 12 4 "p") ]) "line chart spans every gap";
                lineChartThresholdWithoutDuration = flagged (doc {
                  p = chartWithGaps "percent" true "";
                } [ (item 0 0 12 4 "p") ]) "line chart spans every gap";
                lineChartWithoutAppearance = flagged (doc {
                  p = panel {
                    kind = "signoz/TimeSeriesPanel";
                    spec.formatting.unit = "percent";
                  } [ promqlQuery ];
                } [ (item 0 0 12 4 "p") ]) "line chart spans every gap";
                numberTileHasNoGapToBreak = clean (
                  doc {
                    p = panel {
                      kind = "signoz/NumberPanel";
                      spec.formatting.unit = "percent";
                    } [ promqlQuery ];
                  } [ (item 0 0 6 4 "p") ]
                );
                malformedFile = flagged 42 "not a JSON object";
              };
            in
            pkgs.runCommand "signoz-dashboard-lint-selftest" (lib.mapAttrs (_: builtins.toJSON) legs) ''
              fail() { echo "SELFTEST FAIL: signoz-dashboard-lint: $*" >&2; exit 1; }
              for leg in ${toString (builtins.attrNames legs)}; do
                [ "''${!leg}" = "true" ] || fail "leg $leg is ''${!leg}: lib/signoz-dashboard-lint.nix lost a rule or its fixture"
              done
              echo "signoz-dashboard-lint: ${toString (builtins.length (builtins.attrNames legs))} legs green"
              touch $out
            '';

          binary-coverage-lint = pkgs.runCommand "binary-coverage-lint" { } ''
            ${binaryCoverageScanner} ${root}/modules ${root}/platforms ${root}/lib
            touch $out
          '';

          # Negative test THROUGH nix (the signoz-query-lint v1 nullglob
          # lesson: never trust an exit-0 check you wrote without proving
          # it fails on the historical bug shape). Fixtures carry the exact
          # incident shapes; the scanner must flag them and stay quiet on
          # the compliant twin.
          binary-coverage-selftest =
            let
              evilAwk = pkgs.writeText "evil-awk.nix" ''
                { config, ... }: {
                  systemd.services.evil-balance.serviceConfig.ExecStart =
                    "/bin/sh -c 'btrfs filesystem usage / | awk \"{print \\$3}\"'";
                }
              '';
              evilPython = pkgs.writeText "evil-python.nix" ''
                { config, ... }: {
                  # NB: single-line text on purpose — nested indented
                  # strings would need triple-quote escaping; a mid-line
                  # python3 mention is exactly what the usage-side grep
                  # sees in real modules.
                  environment.etc."evil-daemon.py".text = "#!/usr/bin/env python3\nimport time\ntime.sleep(3600)\n";
                }
              '';
              goodTwin = pkgs.writeText "good-twin.nix" ''
                { config, pkgs, ... }: {
                  systemd.services.good-balance = {
                    path = with pkgs; [ gawk btrfs-progs ];
                    serviceConfig.ExecStart = "/bin/sh -c 'btrfs filesystem usage / | awk \"{print \\$3}\"'";
                  };
                  systemd.services.good-daemon = {
                    path = [ pkgs.python3 ];
                    serviceConfig.ExecStart = "/bin/sh -c 'cat /etc/x > /dev/null'";
                    environment.etc."good.py".text = "#!/usr/bin/env python3\n";
                  };
                }
              '';
              evilTree =
                pkgs.runCommand "evil-tree" { }
                  "mkdir -p $out && cp ${evilAwk} ${evilPython} ${goodTwin} $out/";
              goodTree = pkgs.runCommand "good-tree" { } "mkdir -p $out && cp ${goodTwin} $out/";
              scan = tree: "${binaryCoverageScanner} ${tree} 2>&1";
            in
            pkgs.runCommand "binary-coverage-selftest" { } ''
              # 1. compliant tree must PASS silently
              if ! res=$( ${scan goodTree} ); then
                echo "SELFTEST FAIL: scanner flagged the compliant fixture:"; echo "$res"; exit 1
              fi
              # 2. evil tree must FAIL and NAME both evil fixtures
              if res=$( ${scan evilTree} ); then
                echo "SELFTEST FAIL: scanner passed the evil fixtures (phantom-green lint)"; exit 1
              fi
              echo "$res" | grep -q 'evil-awk.nix' || { echo "SELFTEST FAIL: awk rule did not fire"; exit 1; }
              echo "$res" | grep -q 'evil-python.nix' || { echo "SELFTEST FAIL: python3 rule did not fire"; exit 1; }
              touch $out
            '';

          gitleaks-coverage-selftest = pkgs.runCommand "gitleaks-coverage-selftest" { } ''
            set -u
            cfg=${root}/.gitleaks.toml
            fixtures=${root}/tests/fixtures/gitleaks
            work=$(mktemp -d)
            trap 'rm -rf "$work"' EXIT
            expand_templates() {
              local f="$1"
              # Expand runtime-derived templates (no-op where absent):
              # entropy must stay realistic or the rules' entropy gates kill
              # the detection this check exists to prove. @HEX40@: 40-hex.
              # @ULID26@: Crockford-base32 ULID shape — sha256('systemnix-ulid-fixture-v3'),
              # sequence entropy 4.36, above generic-api-key's 3.5 gate
                           # (hex-derived 26-char forms measured 3.14 and pass UNDER it —
              # the derivation alphabet matters, verified live 2026-11-03).
              # @SLACKBODY@: 30-char uppercase body for the default
              # slack-bot-token rule (extend.useDefault is load-bearing here).
              # The fixture's FIXED numeric segments are allowlisted in
              # .gitleaks.toml (the daemon-sweep wedge fix, 17f14463b) so the
              # TRACKED template cannot trip the hook — the expansion below
              # ALSO rewrites those numerics so the scanned COPY is not
              # covered by that allowlist entry (else the detect leg no-ops).
              sed -i \
                -e "s/@HEX40@/$(printf 'systemnix-gitleaks-coverage-fixture' | sha256sum | cut -c1-40)/" \
                -e "s/@ULID26@/YFF14Q7903ZAKNTQH2CMVVPR6F/" \
                -e "s/xoxb-5146853142503-5231104720195-/xoxb-$(printf 'systemnix-slack-num1' | sha256sum | cut -c1-13)-$(printf 'systemnix-slack-num2' | sha256sum | cut -c1-13)-/" \
                -e "s/@SLACKBODY@/$(printf 'systemnix-slack-fixture' | sha256sum | cut -c1-30 | tr 'a-f' 'A-F')/" \
                "$f"
            }
            expect_detect() {
              local fixture="$1" label="$2" d
              d=$(mktemp -d "$work/d.XXXXXX")
              cp "$fixtures/$fixture" "$d/"
              expand_templates "$d/$fixture"
              if ${pkgs.gitleaks}/bin/gitleaks detect --no-git --no-banner --source "$d" --config "$cfg" >/dev/null 2>&1; then
                echo "SELFTEST FAIL: gitleaks did NOT detect $label (fixture: $fixture) — rule dead or fixture drifted (phantom coverage)"
                exit 1
              fi
            }
            expect_detect "positive-square.txt" "the sq0atp- Square access-token rule"
            expect_detect "positive-sourcegraph.txt" "the sgp_ sourcegraph access-token rule"
            expect_detect "positive-sourcegraph-local.txt" "the sgp_local_ sourcegraph access-token alternative"
            # Allowlist over-breadth control: a NOVEL ULID in the exact
            # oauth_login journal shape that produced the real FP MUST trip
            # generic-api-key — if an allowlist edit broadens the ULID
            # literals to any-ULID, this leg goes silent and fails loudly.
            expect_detect "positive-user-id-novel-ulid.txt" "generic-api-key on a NOVEL ULID in the oauth_login shape (allowlist over-breadth control)"
            # Slack coverage comes from extend.useDefault (slack-bot-token,
            # live-verified 2026-11-03 incl. bare-context xoxb-) — NOT a repo
            # rule. If useDefault breaks or upstream drops the rule, this
            # leg catches the silent coverage loss.
            expect_detect "positive-slack.txt" "the default slack-bot-token rule (extend.useDefault pinned)"
            expect_clean() {
              local fixture="$1" label="$2" d
              d=$(mktemp -d "$work/d.XXXXXX")
              cp "$fixtures/$fixture" "$d/"
              # SAME template expansion as expect_detect — without it the
              # negatives are scanned as the literal "@HEX40@" string
              # (vacuously clean: no hex for any rule to match, and a
              # corrupted fixture stays undetectable — caught by
              # scripts/negative-test-lints.sh gitleaks/negative-fixture-corrupt
              # on 2026-09-15).
              expand_templates "$d/$fixture"
              if ! ${pkgs.gitleaks}/bin/gitleaks detect --no-git --no-banner --source "$d" --config "$cfg" >/dev/null 2>&1; then
                echo "SELFTEST FAIL: $label tripped gitleaks (fixture: $fixture)"
                ${pkgs.gitleaks}/bin/gitleaks detect --no-git --no-banner --source "$d" --config "$cfg" || true
                exit 1
              fi
            }
            expect_clean "negative-bare-hex.txt" "bare low-entropy 40-hex git SHA"
            expect_clean "negative-hex-no-keyword.txt" "HIGH-entropy 40-hex without rule keywords"
            expect_clean "negative-hex-with-keyword.txt" "bare 40-hex with rule keywords (sourcegraph rule overridden — the rev-pin false-positive class)"
            # Load-bearing-literal pin: the allowlisted Pocket-ID user-id in
            # its oauth_login journal shape stays clean BECAUSE of the
            # literal allowlist entry (allowlist regexes match the CAPTURED
            # SECRET region, never the full line — the user_id:"…" line-shape
            # form silently no-oped, live-verified 2026-10-06 and again at
            # fixture-authoring time 2026-11-03: same line with a novel ULID
            # trips generic-api-key).
            expect_clean "negative-user-id-allowed-ulid.txt" "the allowlisted Pocket-ID user-id literal in its oauth_login journal shape"
            echo "gitleaks coverage: 5 positive classes detected, 4 negative classes clean"
            touch $out
          '';

          # Secret-history scanner selftest (2026-11-03, superb-v3 S-0001):
          # proves scan-history-secrets.sh still (a) catches novel real-shape
          # keys, (b) skips value-digest + blob allowlisted canaries visibly,
          # and (c) is immune to the task-<tq-id> filename phantom class that
          # drowned CI for weeks (~140 phantom "sk-" variants across 1,194
          # blobs — the \b-anchoring regression pin). Exercises the allowlist
          # machinery through the SECRET_HISTORY_EXTRA_* env extension points
          # so the static production lists stay unpolluted.
          secret-history-scanner-selftest =
            pkgs.runCommand "secret-history-scanner-selftest"
              {
                nativeBuildInputs = [
                  pkgs.git
                  pkgs.python3
                ];
              }
              ''
                set -u
                scanner=${root}/scripts/scan-history-secrets.sh
                work=$(mktemp -d)
                trap 'rm -rf "$work"' EXIT

                mktree() {
                  git init -q "$1"
                  git -C "$1" config user.email selftest@invalid
                  git -C "$1" config user.name selftest
                }
                commit() { git -C "$1" add -A && git -C "$1" commit -qm "$2"; }

                # L1 clean repo -> OK
                mktree "$work/clean"
                echo "hello" > "$work/clean/readme.md"
                commit "$work/clean" "clean"
                bash "$scanner" "$work/clean" | grep -q '^OK: no secrets' \
                  || { echo "SELFTEST FAIL L1: clean repo not OK"; exit 1; }

                # L2 task-filename regression pin -> OK (the \b fix)
                mktree "$work/taskid"
                echo "see docs/status/tasks/2026-10-08_00-09_task-000001a11c56d902302f02b8200000000.md" > "$work/taskid/note.md"
                commit "$work/taskid" "task id"
                bash "$scanner" "$work/taskid" | grep -q '^OK: no secrets' \
                  || { echo "SELFTEST FAIL L2: task-<tq-id> filename tripped the OpenAI rule (\\b regression)"; exit 1; }

                # L3 novel real-shape synthetic key -> MUST FAIL
                mktree "$work/real"
                printf 'key = syn_%s\n' "$(printf 'selftest-novel-key' | sha256sum | cut -c1-32)" > "$work/real/cfg.txt"
                commit "$work/real" "real"
                if bash "$scanner" "$work/real" >/dev/null 2>&1; then
                  echo "SELFTEST FAIL L3: novel syn_ key NOT caught"; exit 1
                fi

                # L4 value-digest allowlisted canary -> OK + visible SKIP line
                mktree "$work/canary"
                canary="re_$(printf 'selftest-canary-value' | sha256sum | cut -c1-33)"
                printf 'canary = %s\n' "$canary" > "$work/canary/c.txt"
                commit "$work/canary" "canary"
                dig=$(printf '%s' "$canary" | sha256sum | cut -d' ' -f1)
                SECRET_HISTORY_EXTRA_VALUE_DIGESTS="$dig" bash "$scanner" "$work/canary" | tee "$work/l4.log" | grep -q '^OK: no secrets' \
                  || { echo "SELFTEST FAIL L4: digest-allowlisted canary still failed"; exit 1; }
                grep -q '^SKIP  Resend API key' "$work/l4.log" \
                  || { echo "SELFTEST FAIL L4: allowlist skip not VISIBLE in output"; exit 1; }

                # L5 blob-allowlisted PEM (generic-header class) -> OK
                mktree "$work/pem"
                printf 'binary\x00junk-----BEGIN OPENSSH PRIVATE KEY-----\x00more\n' > "$work/pem/img.qcow2"
                commit "$work/pem" "pem"
                pemblob=$(git -C "$work/pem" rev-parse HEAD:img.qcow2)
                SECRET_HISTORY_EXTRA_BLOBS="$pemblob" bash "$scanner" "$work/pem" | grep -q '^OK: no secrets' \
                  || { echo "SELFTEST FAIL L5: blob-allowlisted PEM still failed"; exit 1; }
                # ...and the SAME PEM without the blob allow -> MUST FAIL (the
                # blob gate is the only thing standing between us and muting
                # every PEM in history)
                if bash "$scanner" "$work/pem" >/dev/null 2>&1; then
                  echo "SELFTEST FAIL L5b: un-allowlisted PEM not caught"; exit 1
                fi

                echo "secret-history scanner: clean/task-id/novel/digest/blob legs green"
                touch $out
              '';

          # Lock-audit selftest (2026-10-02 dedup): proves the eval-time
          # flake.lock gate (lib/lock-audit.nix, forced via allEvalGuards)
          # actually fires. Mirrors the gitleaks-coverage pattern: a guard
          # that has never seen a positive fixture is phantom coverage —
          # the audit's first live run caught a real miss (emeet-pixyd),
          # and this check pins that behavior. All legs evaluate at CHECK
          # EVAL time (pure Nix, no nix binary in the sandbox — the
          # in-sandbox nix eval approach fails on missing state dirs);
          # the bash only asserts the precomputed verdicts.
          lock-audit-selftest =
            let
              auditWith =
                lockFile: deliberate:
                (import (root + "/lib/lock-audit.nix") {
                  lock = builtins.fromJSON (builtins.readFile lockFile);
                  inherit deliberate;
                });
              legs = {
                clean = builtins.toJSON (auditWith (root + "/tests/fixtures/lock-audit/clean.lock") { });
                dup = builtins.toJSON (auditWith (root + "/tests/fixtures/lock-audit/evil-dup.lock") { });
                drift = builtins.toJSON (auditWith (root + "/tests/fixtures/lock-audit/evil-drift.lock") { });
                infraDup = builtins.toJSON (
                  auditWith (root + "/tests/fixtures/lock-audit/evil-infra-dup.lock") { }
                );
                aliasCollision = builtins.toJSON (
                  auditWith (root + "/tests/fixtures/lock-audit/evil-alias-collision.lock") { }
                );
                deepTreefmt = builtins.toJSON (
                  auditWith (root + "/tests/fixtures/lock-audit/evil-deep-treefmt.lock") { }
                );
                deepTreefmtPaths = builtins.toJSON (
                  auditWith (root + "/tests/fixtures/lock-audit/evil-deep-treefmt-paths.lock") { }
                );
                allowlisted = builtins.toJSON (
                  auditWith (root + "/tests/fixtures/lock-audit/allowlisted.lock") {
                    "tool.nixpkgs" = "fixture reason";
                  }
                );
                stale = builtins.toJSON (
                  auditWith (root + "/tests/fixtures/lock-audit/clean.lock") {
                    "ghost.nixpkgs" = "x";
                  }
                );
                # identity-duplicate legs (2026-12-17 lock dedup): two nodes
                # with one `locked` block, and every class that is HELD.
                identityDup = builtins.toJSON (
                  auditWith (root + "/tests/fixtures/lock-audit/evil-identity-dup.lock") { }
                );
                identityPinned = builtins.toJSON (
                  auditWith (root + "/tests/fixtures/lock-audit/pinned-identity-dup.lock") { }
                );
                identityRevPinned = builtins.toJSON (
                  auditWith (root + "/tests/fixtures/lock-audit/rev-pinned-identity-dup.lock") { }
                );
                identityRootTwin = builtins.toJSON (
                  auditWith (root + "/tests/fixtures/lock-audit/root-twin.lock") { }
                );
                identityDeliberate = builtins.toJSON (
                  auditWith (root + "/tests/fixtures/lock-audit/deliberate-identity-dup.lock") { }
                );
                identityDeliberateAllowed = builtins.toJSON (
                  auditWith (root + "/tests/fixtures/lock-audit/deliberate-identity-dup.lock") {
                    "tool.nixpkgs" = "fixture reason";
                  }
                );
              };
            in
            pkgs.runCommand "lock-audit-selftest"
              {
                inherit (legs)
                  clean
                  dup
                  drift
                  infraDup
                  aliasCollision
                  deepTreefmt
                  deepTreefmtPaths
                  allowlisted
                  stale
                  identityDup
                  identityPinned
                  identityRevPinned
                  identityRootTwin
                  identityDeliberate
                  identityDeliberateAllowed
                  ;
              }
              ''
                set -u
                fail() { echo "SELFTEST FAIL: $1"; exit 1; }
                [ "$clean" = "[]" ] || fail "clean fixture produced violations: $clean"
                echo "$dup" | grep -q 'tool' && echo "$dup" | grep -q 'flake-parts' \
                  || fail "evil-dup (same-rev duplicate edge) not flagged: $dup"
                echo "$drift" | grep -q 'fod-tool' && echo "$drift" | grep -q 'nixpkgs' \
                  || fail "evil-drift (foreign-rev edge) not flagged: $drift"
                echo "$infraDup" | grep -q 'hook-tool' && echo "$infraDup" | grep -q 'git-hooks' \
                  || fail "evil-infra-dup (git-hooks own-copy edge) not flagged: $infraDup"
                echo "$infraDup" | grep -q 'compat-tool' && echo "$infraDup" | grep -q 'flake-compat' \
                  || fail "evil-infra-dup (flake-compat own-copy edge) not flagged: $infraDup"
                echo "$aliasCollision" | grep -q 'tool' && echo "$aliasCollision" | grep -q 'flake-parts' \
                  || fail "evil-alias-collision (edge names a root input but points at its own node — the art-dupl blind spot) not flagged: $aliasCollision"
                echo "$deepTreefmt" | grep -q 'toolB' && echo "$deepTreefmt" | grep -q 'treefmt-nix' \
                  || fail "evil-deep-treefmt (deep copy of treefmt-nix under a tool's tool — the discordsync → art-dupl_3 class) not flagged: $deepTreefmt"
                echo "$deepTreefmt" | grep -Fq 'at input path toolA/toolB' \
                  && echo "$deepTreefmt" | grep -Fq 'toolA.inputs.toolB.inputs.treefmt-nix.follows = ' \
                  || fail "evil-deep-treefmt violation names neither its input path nor the paste-ready override (lock node keys are renumbered by relocks): $deepTreefmt"
                echo "$deepTreefmtPaths" | grep -Fq 'at input paths toolA/toolB, toolC/toolB' \
                  && echo "$deepTreefmtPaths" | grep -Fq 'toolA.inputs.toolB.inputs.treefmt-nix.follows = ' \
                  && echo "$deepTreefmtPaths" | grep -Fq 'toolC.inputs.toolB.inputs.treefmt-nix.follows = ' \
                  && echo "$deepTreefmtPaths" | grep -Fq 'no root input path reaches this node (orphan)' \
                  || fail "evil-deep-treefmt-paths (one deep copy shared by two consumers + an orphan copy) does not list every consumer's override and the orphan fallback: $deepTreefmtPaths"
                [ "$allowlisted" = "[]" ] || fail "deliberate-allowlisted edge flagged (qmd/discordsync class): $allowlisted"
                echo "$stale" | grep -q 'matches no live edge' \
                  || fail "stale deliberate entry not flagged (table rot): $stale"
                # the verdicts arrive JSON-escaped (quotes are backslashed): match without quote characters
                echo "$identityDup" | grep -Fq 'lib-b.inputs.dep-src.follows = ' \
                  && echo "$identityDup" | grep -Fq 'lib-a/dep' \
                  && echo "$identityDup" | grep -Fq 'tool.inputs.lint.inputs.dep.follows = ' \
                  && echo "$identityDup" | grep -Fq 'same store path' \
                  || fail "evil-identity-dup (two floating twins of one locked content, root-level and deep) not flagged with paste-ready lines: $identityDup"
                echo "$identityPinned" | grep -Fq 'lib-a.inputs.dep.follows = ' \
                  && echo "$identityPinned" | grep -Fq 'lib-b/dep-src' \
                  && ! grep -Fq 'lib-b/dep-src (node dep_2' <<<"$identityPinned" \
                  && ! grep -Fq 'tool/lint/dep (node dep_3' <<<"$identityPinned" \
                  || fail "pinned-identity-dup: a tag-pinned canonical and a rev-pinned twin are both held, the floating member follows the canonical: $identityPinned"
                echo "$identityRevPinned" | grep -Fq 'lib-a.inputs.dep.follows = ' \
                  && echo "$identityRevPinned" | grep -Fq 'lib-b/dep-src' \
                  && ! grep -Fq 'dep-src (node dep_2' <<<"$identityRevPinned" \
                  || fail "rev-pinned-identity-dup: a rev-pinned twin is held and is the canonical the floating member follows, never flagged: $identityRevPinned"
                echo "$identityRootTwin" | grep -Fq 'lib-a.inputs.dep.follows = ' \
                  && echo "$identityRootTwin" | grep -Fq 'dep-raw' \
                  && echo "$identityRootTwin" | grep -Fq 'tool.inputs.lint.inputs.dep.follows = ' \
                  && ! grep -Fq 'dep-raw (node' <<<"$identityRootTwin" \
                  && ! grep -Fq 'dep-raw2' <<<"$identityRootTwin" \
                  || fail "root-twin: two root names over one source are held (never re-pointed); every other member follows the first root name: $identityRootTwin"
                echo "$identityDeliberate" | grep -Fq 'tool/nixpkgs (node nixpkgs_2' \
                  || fail "deliberate-identity-dup without its row not flagged: $identityDeliberate"
                [ "$identityDeliberateAllowed" = "[]" ] \
                  || fail "a deliberate row must excuse the identity twin too: $identityDeliberateAllowed"
                echo "lock-audit: 15 legs green (clean, dup, drift, infra-dup, alias-collision, deep-treefmt, deep-treefmt-paths, allowlisted, stale-deliberate, identity-dup, identity-pinned, identity-rev-pinned, identity-root-twin, identity-deliberate, identity-deliberate-allowed)"
                touch $out
              '';

          # FEATURES enable-drift selftest (2026-10-25, F11-F13): proves the
          # standing gate (lib/features-drift.nix + checks.features-drift)
          # fires on ✅-over-disabled and 🔧-over-enabled rows and skips
          # ambiguous-prefix / unmapped files by design. Fixture text mirrors
          # the FEATURES service-table row shape; maps are synthetic. Since
          # 2026-12-20 two more legs: a row that cites a file outside the
          # module directories is not judged (another host's module that
          # shares a module's name), one under a module directory still is.
          features-drift-selftest =
            let
              text = ''
                | Good service   | ✅     | `good.nix`            | enabled and truthful |
                | Sad service    | ✅     | `sad.nix`             | claims enabled, eval says false (forgejo-repos class) |
                | Lazy service   | 🔧     | `lazy.nix`            | claims disabled, eval says enabled |
                | Off service    | 🔧     | `off.nix`             | disabled and truthful |
                | Twin service   | ✅     | `twin.nix`            | ambiguous prefix (twin-a/twin-b) — skipped |
                | Void service   | ✅     | `void.nix`            | no namespace — skipped |
                | Laptop client  | ✅     | `platforms/nixos/broadwell/netbird.nix` | another host's module that shares a module name: not judged |
                | Far sad        | ✅     | `modules/nixos/services/sad.nix` | a full path under a module directory: judged |
              '';
              baseMap = {
                good = true;
                sad = false;
                lazy = true;
                off = false;
                twin-a = true;
                twin-b = false;
                netbird = false;
              };
              verdict = import (root + "/lib/features-drift.nix") {
                inherit text;
                moduleDirs = [
                  "modules/nixos/services"
                  "modules/nixos/desktop"
                ];
                moduleFiles = [
                  "good.nix"
                  "sad.nix"
                  "lazy.nix"
                  "off.nix"
                  "twin.nix"
                  "void.nix"
                  "netbird.nix"
                ];
                enabledMap = baseMap;
              };
              verdictJSON = builtins.toJSON verdict.violations;
            in
            pkgs.runCommand "features-drift-selftest"
              {
                inherit verdictJSON;
                guarded = toString verdict.guarded;
                ambiguous = toString verdict.skippedAmbiguous;
                unmapped = toString verdict.skippedUnmapped;
              }
              ''
                set -u
                fail() { echo "SELFTEST FAIL: $1"; exit 1; }
                echo "$verdictJSON" | grep -q 'sad' && echo "$verdictJSON" | grep -q 'enable = false' \
                  || fail "✅-over-disabled row not flagged: $verdictJSON"
                echo "$verdictJSON" | grep -q 'lazy' && echo "$verdictJSON" | grep -q 'enable = true' \
                  || fail "🔧-over-enabled row not flagged: $verdictJSON"
                echo "$verdictJSON" | grep -qv 'good' && echo "$verdictJSON" | grep -qv 'off' \
                  || fail "truthful rows flagged: $verdictJSON"
                echo "$verdictJSON" | grep -qv 'netbird' \
                  || fail "a row citing another host's module (a path outside the module directories) was judged: $verdictJSON"
                echo "$verdictJSON" | grep -q 'Far sad' \
                  || fail "a row citing a module by its full path under a module directory was not judged: $verdictJSON"
                [ "$guarded" = "5" ] || fail "expected 5 guarded rows (good/sad/lazy/off incl. flagged, and far sad), got $guarded"
                [ "$ambiguous" = "1" ] || fail "expected 1 ambiguous skip (twin), got $ambiguous"
                [ "$unmapped" = "1" ] || fail "expected 1 unmapped skip (void), got $unmapped"
                echo "features-drift: 7 legs green (wrong-disabled, wrong-enabled, truthful-clean, ambiguous-skip, unmapped-skip, foreign-path-skip, module-path-judged)"
                touch $out
              '';

          # flake-input-pin-audit selftest (2026-10-14): proves the eval-time
          # hardcoded-version-pin gate (lib/flake-input-pin-audit.nix, forced
          # via allEvalGuards) fires on every pin class and stays quiet on
          # every floating class. Mirrors the lock-audit-selftest pattern:
          # fixtures + precomputed verdicts, all legs evaluated at CHECK
          # EVAL time (pure Nix), bash only asserts. The fixture source text
          # exercises BOTH declaration forms (name.url = and name = { url = }).
          flake-input-pin-audit-selftest =
            let
              fixture = root + "/tests/fixtures/flake-input-pin-audit";
              auditWith =
                source: lockFile: allowlist:
                (import (root + "/lib/flake-input-pin-audit.nix") {
                  flakeSource = builtins.readFile source;
                  lock = builtins.fromJSON (builtins.readFile lockFile);
                  inherit allowlist;
                });
              emptySource = builtins.toFile "empty-inputs.nix" "inputs = {\n}\n";
              sample = auditWith "${fixture}/sample-flake.nix" "${fixture}/clean.lock" { };
              legs = {
                violations = builtins.toJSON sample.violations;
                warnings = builtins.toJSON sample.warnings;
                allowlisted =
                  builtins.toJSON
                    (auditWith "${fixture}/sample-flake.nix" "${fixture}/clean.lock" {
                      sha40-path = "fixture reason";
                    }).warnings;
                stale =
                  builtins.toJSON
                    (auditWith "${fixture}/sample-flake.nix" "${fixture}/clean.lock" {
                      ghost-input = "x";
                    }).violations;
                lockRevQuery = builtins.toJSON (auditWith emptySource "${fixture}/rev-query.lock" { }).violations;
              };
            in
            pkgs.runCommand "flake-input-pin-audit-selftest"
              {
                inherit (legs)
                  violations
                  warnings
                  allowlisted
                  stale
                  lockRevQuery
                  ;
              }
              ''
                set -u
                fail() { echo "SELFTEST FAIL: $1"; exit 1; }
                # Every pin class flagged with its input name:
                for cls in \
                  'sha40-path: hard REV pin (?ref=aaaaaaaaaa' \
                  'sha7-path: hard REV pin' \
                  'tag-path: VERSION/TAG pin (?ref=v2.8.3' \
                  'dotted-path: VERSION/TAG pin (?ref=24.05' \
                  'ref-tags: VERSION/TAG pin (?ref=refs/tags/v1.0.0' \
                  'ref-sha: hard REV pin (?ref=bbbbbbbbbb' \
                  'rev-query: URL carries ?rev='; do
                  echo "$violations" | grep -q "$cls" || fail "pin class not flagged: $cls — got: $violations"
                done
                # Every floating class quiet:
                for ok in branch-path ref-master ref-heads-main stable-branch fork-branch local-interim; do
                  echo "$violations" | grep -q "\"$ok:" && fail "floating input flagged: $ok — got: $violations"
                done
                [ "$warnings" = "[]" ] || fail "clean sample produced warnings: $warnings"
                echo "$allowlisted" | grep -q 'sha40-path is deliberately pinned — fixture reason' \
                  || fail "allowlisted pin not traced as warning: $allowlisted"
                echo "$stale" | grep -q "'ghost-input' matches no live pin" \
                  || fail "stale allowlist entry not flagged (lift-forcing teeth): $stale"
                echo "$lockRevQuery" | grep -q 'bad: flake.lock original carries ?rev=' \
                  || fail "lock-surface ?rev= not flagged: $lockRevQuery"
                echo "$lockRevQuery" | grep -q '"local' \
                  && fail "git+file lock original flagged (must stay exempt): $lockRevQuery"
                echo "flake-input-pin-audit: 7 pin classes flagged, 6 floating classes quiet, allowlist + stale + lock-surface legs green"
                touch $out
              '';

          # forgejo-family-condition selftest (2026-10-19): proves the
          # freeze-18 family-gate scanner (lib/forgejo-family-condition-audit.nix)
          # flags every ungated forgejo*/gitea* unit class and stays quiet on
          # compliant/exempt/non-family ones. Mirrors the lock-audit-selftest
          # pattern: pure-Nix fixtures evaluated at CHECK EVAL time, bash only
          # asserts the precomputed verdicts.
          forgejo-family-condition-selftest =
            let
              audit = import (root + "/lib/forgejo-family-condition-audit.nix");
              marker = "/var/lib/forgejo/.subvol-migrated";
              gated = {
                unitConfig.ConditionPathExists = [ marker ];
              };
              otherCondition = {
                unitConfig.ConditionPathExists = [ "/some/other/condition" ];
              };
              unconditioned = { };
              run =
                units:
                builtins.getAttr "offenders" (audit {
                  inherit (pkgs) lib;
                  inherit units;
                  stateDir = "/var/lib/forgejo";
                  exemptUnits = [ "forgejo-census" ];
                });
              legs = {
                clean = builtins.toJSON (run {
                  "forgejo-app" = gated;
                  "gitea-runner-evo-x2" = gated;
                });
                offender = builtins.toJSON (run {
                  "forgejo-app" = gated;
                  "gitea-runner-evo-x2" = unconditioned;
                });
                wrongMarker = builtins.toJSON (run {
                  "forgejo-backup" = otherCondition;
                });
                exempt = builtins.toJSON (run {
                  "forgejo-census" = unconditioned;
                });
                nonFamily = builtins.toJSON (run {
                  "paperless-web" = unconditioned;
                });
                customStateDir = builtins.toJSON (
                  builtins.getAttr "offenders" (audit {
                    inherit (pkgs) lib;
                    units = {
                      "forgejo-app" = gated;
                    };
                    stateDir = "/data/forgejo";
                  })
                );
              };
            in
            # `legs` (not { inherit legs; }): runCommand's env attrset takes
            # the per-leg JSON strings directly — the inherit form coerced
            # the whole attrset to a string and failed check eval.
            pkgs.runCommand "forgejo-family-condition-selftest" legs ''
              set -u
              fail() { echo "SELFTEST FAIL: $1"; exit 1; }
              [ "$clean" = "[]" ] || fail "compliant family flagged: $clean"
              echo "$offender" | grep -q 'gitea-runner-evo-x2' \
                || fail "ungated gitea-runner-class unit not flagged (the freeze-18 miss): $offender"
              echo "$wrongMarker" | grep -q 'forgejo-backup' \
                || fail "unit with a non-marker condition not flagged: $wrongMarker"
              [ "$exempt" = "[]" ] || fail "exempted unit flagged: $exempt"
              [ "$nonFamily" = "[]" ] || fail "non-family unit flagged: $nonFamily"
              echo "$customStateDir" | grep -q 'forgejo-app' \
                || fail "marker not derived from stateDir (stale-path gate): $customStateDir"
              echo "forgejo-family-condition: 6 legs green (clean, ungated-offender, wrong-marker, exempt, non-family, stateDir-derived-marker)"
              touch $out
            '';

          # Recursive chown/chmod walks in modules that also configure
          # Bind*Paths: systemd builds the mount namespace BEFORE any
          # ExecStartPre, so a recursive ownership walk descends into the
          # bind (EROFS on read-only binds; cross-filesystem mutation on
          # writable ones). -xdev does NOT protect same-filesystem binds
          # (shared st_dev on one BTRFS subvol) — prune the exact path.
          # FAILING since 2026-09-14 (multiple clean CI cycles passed
          # since the 2026-08-20 hermes incident).
          chown-vs-bind-audit = pkgs.runCommand "chown-vs-bind-audit" { } ''
            warn=0
            for f in $(grep -rlE 'Bind(ReadOnly|ReadWrite)?Paths' ${root}/modules); do
              if grep -nE '(chown|chmod) -R' "$f" | grep -vE '^[0-9]+:[[:space:]]*#'; then
                echo "WARN: $f: recursive chown/chmod -R in a module with Bind*Paths — use find with -prune on the bind target instead"
                warn=1
              fi
              if grep -nE 'find .*(chown|chmod)' "$f" | grep -vE '^[0-9]+:[[:space:]]*#' | grep -vE -- '-prune|-xdev'; then
                echo "WARN: $f: find chown/chmod walk without -prune/-xdev in a module with Bind*Paths"
                warn=1
              fi
            done
            if [ "$warn" -ne 0 ]; then
              echo "FAIL: recursive ownership walks coexist with bind mounts — fix the lines above (find with -prune on the bind target, never chown/chmod -R)"
              exit 1
            fi
            touch $out
          '';
        };
    };
}
