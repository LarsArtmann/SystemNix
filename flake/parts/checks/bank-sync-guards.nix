# Eval guards for bank-sync's legal entities (2026-12-30).
#
# WHY: the `entities:` block of bank-sync is config-file-only, and it
# reached production twice late. The upstream NixOS module had no option
# for a file (the daemon rendered every account as Unassigned), and
# `bank-sync run` then dropped the registry even with the file. Neither
# gap changed a unit state, a metric or a page title, so nothing but a
# read of the page saw it. This check reads the HOST config (never a
# drifted copy), validates the rendered file with the daemon's own
# validator and refuses a hand-broken control.
#
#   bank-sync-legal-entities: the unit starts with --config <the rendered
#     file>; every entity owns accounts and carries no registration
#     number (the numbers stay out of this public tree); the registry
#     carries the live tripwire with one condition per entity; the
#     daemon's own `config validate` accepts the rendered file (after
#     `test -s`: it prints `configuration is valid` for a path that does
#     not exist) and refuses a double-mapped control.
{ inputs, ... }:
{
  perSystem =
    {
      pkgs,
      lib,
      system,
      ...
    }:
    lib.mkIf (system == "x86_64-linux") {
      checks.bank-sync-legal-entities =
        let
          host = inputs.self.nixosConfigurations.evo-x2.config;
          cfg = host.services.bank-sync;
          unit = host.systemd.services.bank-sync;
          execStart = toString unit.serviceConfig.ExecStart;
          entry = host.services.integration.bank-sync;
          entities = cfg.legalEntities;
          tripwireName = "Bank-Sync Legal Entities";
          tripwire = lib.findFirst (check: check.name == tripwireName) null entry.checks;
          bankSync = lib.getExe cfg.package;
          # The file's path without its context: lib.hasInfix builds a regex
          # from its first argument, and a regex may not carry store context.
          renderedFile = builtins.unsafeDiscardStringContext (toString cfg.configFile);

          # One balance under two owners: `ValidateEntityDefs` refuses it
          # at load, so the validator must refuse it here too.
          doubleMapped = pkgs.writeText "bank-sync-double-mapped.yaml" ''
            entities:
              - id: "one"
                name: "One Example GmbH"
                kind: "operating"
                balance_ids: [ 7 ]
              - id: "two"
                name: "Two Example GmbH"
                kind: "holding"
                balance_ids: [ 7 ]
          '';

          pin =
            cond: msg:
            lib.optionalString (!cond) ''
              printf '%s\n' ${lib.escapeShellArg "FAIL: ${msg}"} >&2
              exit 1
            '';
          pins =
            pin cfg.enable "bank-sync is disabled on evo-x2"
            +
              pin (cfg.configFile != null)
                "no legal entity is declared on evo-x2 (services.bank-sync.legalEntities): /banks rolls every account into Unassigned"
            +
              pin (cfg.configFile != null && lib.hasInfix "--config ${renderedFile}" execStart)
                "the unit does not start with the rendered entities file (--config): the upstream module's ExecStart changed or the flag was dropped"
            +
              pin (builtins.all (entity: lib.length entity.balanceIds > 0) entities)
                "every declared entity must own at least one balance (an entity without an account is a row that never fills)"
            +
              pin (builtins.all (entity: entity.registration == null) entities)
                "a registration number is in this public tree: a declaration carries id, name, kind and balanceIds (owner, 2026-12-14)"
            + pin (builtins.all (
              entity: lib.match "[a-z][a-z0-9]*(-[a-z0-9]+)*" entity.id != null
            ) entities) "an entity id is not a slug (the dashboard puts it into its links)"
            +
              pin (tripwire != null)
                "the registry carries no '${tripwireName}' check: a lost registry pages nobody while the dashboard stays green"
            +
              pin (tripwire != null && lib.hasInfix "/partials/entities" tripwire.url)
                "the '${tripwireName}' check no longer reads the entities fragment (the observable that needs no account)"
            + pin (
              tripwire != null
              && builtins.all (
                entity:
                builtins.any (
                  condition: lib.hasInfix "data-entity-name=\"${entity.name}\"" condition
                ) tripwire.conditions
              ) entities
            ) "every entity needs its own condition on the '${tripwireName}' check";
        in
        pkgs.runCommand "bank-sync-legal-entities"
          {
            inherit doubleMapped;
          }
          ''
            ${pins}
            file=${lib.escapeShellArg (toString cfg.configFile)}
            test -s "$file" || { echo "FAIL: the rendered entities file is empty or missing: $file" >&2; exit 1; }
            for id in ${lib.escapeShellArgs (map (entity: entity.id) entities)}; do
              grep -q "^- id: \"$id\"$" "$file" || { echo "FAIL: entity '$id' is not in the rendered file" >&2; exit 1; }
            done
            # The validator prints `configuration is valid` for a path that
            # does not exist, so the file was checked to be there first.
            verdict=$(${bankSync} config validate --config "$file" 2>&1) || {
              printf '%s\n' "FAIL: the daemon refuses the rendered entities file:" "$verdict" >&2
              exit 1
            }
            case "$verdict" in
              *"configuration is valid"*) ;;
              *)
                printf '%s\n' "FAIL: unexpected verdict on the rendered entities file: $verdict" >&2
                exit 1
                ;;
            esac
            if ${bankSync} config validate --config "$doubleMapped" >/dev/null 2>&1; then
              echo "FAIL: the validator accepted a double-mapped control: it validates nothing in this sandbox" >&2
              exit 1
            fi
            touch $out
          '';
    };
}
