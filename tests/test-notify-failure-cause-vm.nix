# VM test for the cause line of the failure toast (notify-failure@).
#
# Regression test for the class of 2026-12-21/22: the hook watch of the
# television failed 127 runs in twenty hours, and the 22 toasts that were
# shown said "failed" and the unit's name, never what the unit said.
#
# Boots the REAL module (platforms/nixos/system/scheduled-tasks.nix, not a
# copy; the crush-config input is handed to it the way evo-x2 hands its
# inputs) and drives the real failure route:
#
#   1. a job that fails after it says why -> the toast's unit carries the
#      unit's state and that line, and the secret in it is masked
#   2. a job that fails without a word  -> state and the pointer to the
#      journal, and nothing else
#   3. the dry run prints the same text for the same unit and leaves no
#      toast and no rate-limit state behind
{ pkgs, inputs }:
{
  name = "notify-failure-cause";

  nodes.machine =
    { lib, ... }:
    {
      # The REAL host module, on a bare test host: the input the toast needs
      # is handed over through `_module.args`, the way this tree's test
      # hosts do it. A real host hands its inputs as module arguments
      # (`specialArgs`), which the module reads first; that side is pinned
      # by the module's own assertion and by scripts/test-notify-failure-
      # cause.sh (2026-12-23: reading `_module.args` alone left the
      # redaction program empty on evo-x2 while this test passed).
      _module.args.inputs = { inherit (inputs) crush-config; };
      imports = [
        (import ../platforms/nixos/system/scheduled-tasks.nix)
        (import ../platforms/nixos/system/primary-user.nix)
      ];
      users.primaryUser = "root";
      # The module references the host-overlay package (crush-update-providers);
      # the unit never fires here, it only needs to render.
      systemd.services.crush-update-providers.serviceConfig.ExecStart =
        lib.mkForce "${pkgs.coreutils}/bin/true";

      systemd.services.toast-proof = {
        description = "a job that fails after it says why";
        serviceConfig = {
          Type = "oneshot";
          # The flag and its value are put together at run time, so the tree
          # holds no literal that looks like a credential.
          ExecStart = pkgs.writeShellScript "toast-proof" ''
            echo "toast-proof: the kettle is empty"
            printf 'toast-proof: ERROR: refused, the %s was --%s FAKE%s\n' token token FAKEFAKE
            exit 3
          '';
        };
        unitConfig.OnFailure = [ "notify-failure@%n.service" ];
      };
      systemd.services.toast-quiet = {
        description = "a job that fails without a word";
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${pkgs.coreutils}/bin/false";
        };
        unitConfig.OnFailure = [ "notify-failure@%n.service" ];
      };
      system.stateVersion = "25.11";
    };

  testScript = ''
    machine.start()
    machine.wait_for_unit("multi-user.target")

    def toast_of(job):
        # The job fails, and the failure route runs its unit to the end. The
        # toast of x.service is the unit notify-failure@x.service.service: the
        # instance name carries the job's own suffix (one suffix short reads
        # nothing, and the first version of this test waited on that).
        toast = f"notify-failure@{job}.service"
        machine.fail(f"systemctl start {job}")
        # A count read to the end of the journal, never `grep -q`: the
        # driver runs every command under pipefail, and an early exit of
        # grep turns a present line into a failed pipeline. A toast that
        # does not come fails in a minute, with the unit's journal beside it.
        read = f"journalctl -u {toast} --no-pager -o cat"
        waited = f"test \"$({read} | grep -c 'check journalctl -u {job}')\" -gt 0"
        try:
            machine.wait_until_succeeds(waited, timeout=60)
        except Exception:
            machine.log(f"the journal of {toast}:")
            machine.log(machine.succeed(f"journalctl -u {toast} --no-pager -o verbose | head -c 6000"))
            raise
        return machine.succeed(read)

    # 1. the cause rides along, masked
    text = toast_of("toast-proof.service")
    assert "[exit 3]" in text, text
    assert "toast-proof: ERROR: refused, the token was --token=REDACTED" in text, text
    assert "FAKEFAKE" not in text, text
    assert "kettle" not in text, text   # the quiet line before it is not the cause
    assert "no desktop notification was shown" in text, text   # no notification daemon in the VM

    # 2. a job without a word: the state and the pointer
    text = toast_of("toast-quiet.service")
    assert "toast-quiet.service [exit 1] — check journalctl -u toast-quiet.service" in text, text
    assert "Control process exited" not in text, text   # systemd's own line is not the cause

    # 3. the dry run: the same text, no toast, no state
    shown = machine.succeed("systemctl show notify-failure@toast-proof.service.service -p ExecStart --value")
    script = shown.split("path=", 1)[1].split(" ;", 1)[0]
    before = machine.succeed("find /root/.local/state/notify-failure -type f 2>/dev/null | sort")
    out = machine.succeed(f"NOTIFY_FAILURE_DRY_RUN=1 {script} toast-proof.service")
    assert out.strip() == "Scheduled task failed | toast-proof.service [exit 3]: toast-proof: ERROR: refused, the token was --token=REDACTED — check journalctl -u toast-proof.service", out
    after = machine.succeed("find /root/.local/state/notify-failure -type f 2>/dev/null | sort")
    assert before == after, (before, after)
  '';
}
