# Eval-time guard: a systemd unit carrying a startup gate (mkOidcGate /
# mkDnsGate / hand-rolled clones) MUST have a TimeoutStartSec that covers the
# gate's wait budget — or systemd kills the unit mid-gate and the failure
# looks like the service's own bug.
#
# Incident class (2026-08-31 boot 16:38): dnsblockd needs ~2min at boot to
# load its 3.9M-entry blocklist mapping. The OIDC gate's old 120s budget
# expired marginally → oauth2-proxy + gatus + browser-history failed into
# OnFailure Discord alerts on every slow boot, then self-healed 5s later.
# The same class existed for DNS gates: discordsync's hand-rolled 120s wait
# sat exactly against its own TimeoutStartSec=2min, and searxng's 3min was
# marginal against the (now) 180s mkDnsGate budget.
#
# Floors (budget + margin), one row per gate class:
#   -wait-oidc (300s budget) → TimeoutStartSec ≥ 6min
#   -wait-dns  (180s budget) → TimeoutStartSec ≥ 4min
#   -wait-wan  (900s budget) → TimeoutStartSec ≥ 18min
#
# Detection is by gate-script NAME in ExecStartPre ("<service>-wait-<class>" —
# the naming convention of lib/default.nix helpers, the discordsync clone and
# forgejo.nix's WAN gate). A unit carrying several gates owes the strictest
# floor. "infinity" passes. A missing/unparseable
# TimeoutStartSec fails the assertion — an explicit ceiling above the floor is
# required, deliberately NOT relying on the global DefaultTimeoutStartSec.
#
# Negative test (extendModules + force a violation, expect the assertion):
#   nix eval --impure --expr 'let f = builtins.getFlake (toString /home/lars/projects/SystemNix); in f.nixosConfigurations.evo-x2.extendModules { modules = [{ systemd.services.discordsync.serviceConfig.TimeoutStartSec = lib.mkForce "2min"; }]; }' \
#     --apply 'x: x.config.assertions'   # must contain the gate-timeout message
# Harness legs: scripts/negative-test-lints.sh, CASES=gatetimeout.
#
# -wait-wan (2026-12-02): a DNS gate passes as soon as dnsblockd answers
# locally; on the 14:41 boot it did at 14:46:29 while every upstream query
# still failed, so forgejo-github-sync and forgejo-back-pull started into a
# dead WAN and spent a run, their later phases and an OnFailure page each on
# curl exit 35 / "Could not resolve host". The WAN gate polls
# DNS → TCP → TLS to api.github.com for up to 900s; this floor is what keeps
# a consumer from being killed while it waits.
{
  flake.nixosModules.gate-timeout-audit =
    {
      config,
      lib,
      ...
    }:
    let
      # One row per gate class: the script-name suffix, the TimeoutStartSec
      # floor its consumer must exceed (wait budget + margin) and the label
      # the assertion prints.
      gateClasses = [
        {
          suffix = "-wait-oidc";
          floorSec = 360;
          label = "6min (OIDC gate budget 300s)";
        }
        {
          suffix = "-wait-dns";
          floorSec = 240;
          label = "4min (DNS gate budget 180s)";
        }
        {
          suffix = "-wait-wan";
          floorSec = 1080;
          label = "18min (WAN gate budget 900s)";
        }
      ];

      unitSuffixes = {
        s = 1;
        sec = 1;
        seconds = 1;
        m = 60;
        min = 60;
        minutes = 60;
        h = 3600;
        hr = 3600;
        hours = 3600;
        d = 86400;
        days = 86400;
        w = 604800;
        weeks = 604800;
      };

      # "6min" | "300s" | "1min 30s" | "48h" → seconds; null if unparseable
      parseSystemdSeconds =
        value:
        if !lib.isString value then
          null
        else if lib.trim value == "infinity" then
          null
        else
          let
            tokens = builtins.filter (t: t != "") (lib.split "[[:space:]]+" (lib.trim value));
            parsed = map (tok: builtins.match "([0-9]+)([a-z]*)" tok) tokens;
            secondsOf =
              m:
              let
                n = lib.toIntBase10 (builtins.elemAt m 0);
                suffix = builtins.elemAt m 1;
              in
              if builtins.hasAttr suffix unitSuffixes then n * unitSuffixes.${suffix} else null;
            vals = map (m: if m == null then null else secondsOf m) parsed;
          in
          if parsed == [ ] || builtins.any (v: v == null) vals then null else lib.foldl' (a: b: a + b) 0 vals;

      # Effective TimeoutStartSec from serviceConfig (this repo's convention).
      # `or null` guards against the option being absent from a unit attrset.
      effectiveTimeout = svc: svc.serviceConfig.TimeoutStartSec or null;

      execStartPreStrings =
        svc:
        lib.filter lib.isString (
          lib.toList (svc.serviceConfig.ExecStartPre or null)
          ++ lib.toList (svc.serviceConfig.ExecStart or null)
        );

      hasWaitSuffix = svc: suffix: lib.any (e: lib.hasInfix suffix e) (execStartPreStrings svc);

      # Every gate class the unit's ExecStartPre names; non-empty by filter.
      gatesOf = svc: lib.filter (gate: hasWaitSuffix svc gate.suffix) gateClasses;

      # A unit carrying several gates owes the strictest floor among them.
      strictest =
        gates:
        lib.foldl' (acc: gate: if gate.floorSec > acc.floorSec then gate else acc) (lib.head gates) (
          lib.tail gates
        );

      gateAudits =
        let
          gateUnits = lib.filterAttrs (_name: svc: gatesOf svc != [ ]) config.systemd.services;
        in
        lib.mapAttrsToList (
          name: svc:
          let
            gates = gatesOf svc;
            floor = strictest gates;
            gateNames = lib.concatStringsSep " + " (map (gate: gate.suffix) gates);
            timeout = effectiveTimeout svc;
            seconds = parseSystemdSeconds timeout;
            isInfinity = lib.isString timeout && lib.trim timeout == "infinity";
          in
          {
            # "infinity" is never killed mid-gate, so it satisfies every floor
            # (the header contract; until 2026-12-02 the code failed it).
            assertion = isInfinity || (seconds != null && seconds >= floor.floorSec);
            message =
              "systemd.services.${name} has a startup gate (${gateNames}) but its TimeoutStartSec is "
              + "${if timeout == null then "not set" else "'${timeout}'"}"
              + " — must be ≥ ${floor.label}, or systemd kills the unit mid-gate on slow boots (2026-08-31 class: dnsblockd needs ~2min at boot). See modules/nixos/services/gate-timeout-audit.nix";
          }
        ) gateUnits;
    in
    {
      config.assertions = gateAudits;
    };
}
