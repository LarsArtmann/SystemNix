# VM test for the Hydra layer (modules/nixos/services/hydra.nix).
#
# Proves the chain a render cannot:
#   1. the Forgejo CLI mints both tokens and the evaluator receives its git
#      credential (a PRIVATE repository is fetched)
#   2. the provisioner creates its admin, the project, the jobset and
#      exactly one push webhook, and converging again changes nothing
#   3. Hydra's webhook endpoint rejects an unsigned push (401)
#   4. a flake without inputs is evaluated and built by the local builder,
#      every name of the jobset's `only` list (two names)
#   5. every build lands as a commit status back in Forgejo
#   6. the evaluator's mount namespace hides the secrets directory
#   7. the gauges read the database, and a planted failure raises them
#   8. stopping the evaluator is not a failure of the unit
#   9. a failed database dump leaves no file behind
#
# OIDC is off here: Pocket ID needs a passkey; its first sign-in is the
# owner's live check. The evaluation path itself (restrict-eval, inputs)
# is pinned by the 2026-12-15 experiment in docs/services/hydra.md.
{ pkgs, lib, ... }:
let
  hydraModule = (import ../modules/nixos/services/hydra.nix { }).flake.nixosModules.hydra;
  integrationModule =
    (import ../modules/nixos/services/integration.nix { }).flake.nixosModules.integration;
  lateApplicationsModule =
    (import ../modules/nixos/services/late-applications.nix { }).flake.nixosModules.late-applications;
  # Options-only mock (miniflux test pattern): the module reads
  # services.pocket-id-config.provision.enable for its OIDC switch.
  pocketIdConfigMock =
    { lib, ... }:
    {
      options.services.pocket-id-config = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
        };
        provision.enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
        };
        provision.extraOidcClients = lib.mkOption {
          type = lib.types.listOf lib.types.attrs;
          default = [ ];
        };
      };
    };
in
{
  name = "hydra";

  nodes.machine =
    { lib, ... }:
    {
      imports = [
        hydraModule
        integrationModule
        lateApplicationsModule
        (import ../modules/nixos/services/catalog.nix { }).flake.nixosModules.catalog
        pocketIdConfigMock
        ./test-helpers.nix
      ];

      virtualisation.memorySize = 6144;
      virtualisation.cores = 2;
      nix.settings.substituters = lib.mkForce [ ];
      # Every jobset evaluates a flake: the evaluator's nix-eval-jobs needs the feature.
      nix.settings.experimental-features = lib.mkBefore [
        "nix-command"
        "flakes"
      ];
      # The test script pushes a fixture repository with git; the system
      # PATH carries none (Hydra names its own git through an env file).
      environment.systemPackages = [ pkgs.git ];

      services.forgejo = {
        enable = true;
        package = pkgs.forgejo-lts;
      };

      services.hydra-ci = {
        enable = true;
        oidc.enable = false;
        backup.enable = true;
        # The fixture flake has no inputs: plain http to the VM's Forgejo.
        forgejoUrl = "http://localhost:3000";
        forgejoLocalUrl = "http://127.0.0.1:3000";
        jobsets = [
          {
            name = "smoke";
            repo = "testuser/smoke-flake";
            branch = "main";
            checkinterval = 5;
            keepnr = 1;
            # Two names: a jobset's list arrives as one space-separated
            # string, and the expression must split it into two jobs.
            only = [
              "hello"
              "hello-again"
            ];
          }
        ];
      };
    };

  testScript =
    let
      forgejo = lib.getExe pkgs.forgejo-lts;
      psql = "${pkgs.postgresql}/bin/psql";
      fetchInput = "${pkgs.hydra}/bin/hydra-fetch-input";
    in
    ''
      import json
      import time

      forgejo = "${forgejo}"
      psql = "${psql}"
      fetchInput = "${fetchInput}"

      def sql(query):
          return machine.succeed(f"runuser -u hydra -- {psql} -X -tA -d hydra -c \"{query}\"").strip()

      def api(token, path):
          return machine.succeed(f"curl -fsS -H 'Authorization: token {token}' http://127.0.0.1:3000/api/v1/{path}")

      machine.wait_for_unit("forgejo.service")
      machine.wait_for_open_port(3000)

      with machine.nested("1. forgejo user, repository and an API token"):
          machine.succeed(
              "runuser -u forgejo -- env FORGEJO_WORK_DIR=/var/lib/forgejo "
              + forgejo
              + " admin user create --admin --username testuser --password vm-test-password"
              + " --email testuser@example.org --must-change-password=false"
          )
          test_token = machine.succeed(
              "runuser -u forgejo -- env FORGEJO_WORK_DIR=/var/lib/forgejo "
              + forgejo
              + " admin user generate-access-token --username testuser --token-name test --scopes all --raw"
          ).strip()
          machine.succeed(
              "curl -fsS -X POST -H 'Authorization: token %s' -H 'Content-Type: application/json'"
              " -d '{\"name\":\"smoke-flake\",\"private\":true}' http://127.0.0.1:3000/api/v1/user/repos" % test_token
          )

      with machine.nested("2. Hydra's tokens and credentials land"):
          machine.succeed("systemctl restart hydra-forgejo-token.service")
          machine.succeed("runuser -u hydra -- test -r /var/lib/hydra/evaluator/git-credentials")
          machine.succeed("systemctl restart hydra-evaluator.service hydra-notify.service")
          machine.wait_for_unit("hydra-server.service")
          machine.wait_for_open_port(8121)

      # The pushed commits, oldest first: the build of each gets a status.
      pushed = []

      def push(marker):
          machine.succeed(
              "cd /tmp/smoke && echo 'marker=%s' > marker && git add marker && git commit -qm %s"
              " && git -c http.extraHeader='Authorization: token %s' push -q http://localhost:3000/testuser/smoke-flake.git main"
              % (marker, marker, test_token)
          )
          pushed.append(machine.succeed("cd /tmp/smoke && git rev-parse HEAD").strip())

      with machine.nested("3. the fixture flake, pushed to Forgejo"):
          machine.succeed(
              "git config --global user.name test && git config --global user.email test@example.org"
              " && rm -rf /tmp/smoke && mkdir -p /tmp/smoke && cd /tmp/smoke && git init -q -b main ."
          )
          machine.succeed("cat > /tmp/smoke/flake.nix <<'EOF'\n"
              "{\n  description = \"Hydra VM test fixture\";\n"
              "  outputs = { self }: {\n"
              "    checks.x86_64-linux.hello = builtins.derivation {\n"
              "      name = \"hello\";\n      system = \"x86_64-linux\";\n      builder = \"/bin/sh\";\n"
              # The build reads the pushed marker with shell builtins only (a
              # nix build sandbox has no PATH, so `cat` does not exist there),
              # so every commit is a new derivation: identical derivations are
              # "no changes" to Hydra.
              "      args = [ \"-c\" \". ''${self}/marker; echo $marker > $out\" ];\n    };\n"
              "    checks.x86_64-linux.hello-again = builtins.derivation {\n"
              "      name = \"hello-again\";\n      system = \"x86_64-linux\";\n      builder = \"/bin/sh\";\n"
              "      args = [ \"-c\" \". ''${self}/marker; echo $marker > $out\" ];\n    };\n  };\n}\n"
              "EOF")
          machine.succeed("cd /tmp/smoke && git add flake.nix && git commit -qm init")
          push("one")

      with machine.nested("4. the provisioner converges"):
          machine.succeed("systemctl restart hydra-provision.service")
          hooks = api(test_token, "repos/testuser/smoke-flake/hooks?limit=50")
          machine.log(hooks)
          # Forgejo echoes the URL twice in one hook (url and config.url): count hooks, not URLs.
          assert hooks.count('"type":"gitea"') == 1 and 'push-gitea' in hooks, "exactly one Hydra webhook"
          machine.succeed("systemctl restart hydra-provision.service")
          assert api(test_token, "repos/testuser/smoke-flake/hooks?limit=50").count('"type":"gitea"') == 1, "second run adds nothing"
          jobset = machine.succeed(
              "curl -fsS http://127.0.0.1:8121/jobset/flakes/smoke -H 'Accept: application/json'"
          )
          machine.log(jobset[:400])
          assert '"name":"smoke"' in jobset, "the jobset exists"

      with machine.nested("5. unsigned pushes are refused"):
          code = machine.succeed(
              "curl -s -o /dev/null -w '%{http_code}' -X POST -H 'Content-Type: application/json'"
              " -d '{}' http://127.0.0.1:8121/api/push-gitea"
          ).strip()
          assert code == "401", f"unsigned push answered {code}, not 401"

      # Both plugin-provided inputs fetched the way the evaluator does: once
      # by hand and once inside the running evaluator's namespaces, so a
      # sandbox that kills the fetch worker shows up here and not as silence.
      jobset = json.loads(machine.succeed("curl -fsS -H 'Accept: application/json' http://127.0.0.1:8121/jobset/flakes/smoke"))
      machine.log("fetcherrormsg: " + str(jobset.get("fetcherrormsg")))
      raw = jobset.get("inputs", {})
      inputs = list(raw.values()) if isinstance(raw, dict) else list(raw)
      machine.log("inputs: " + str(inputs))
      envline = machine.succeed("systemctl show -p Environment --value hydra-evaluator.service").strip()
      evalpid = machine.succeed("systemctl show -p MainPID --value hydra-evaluator.service").strip()
      for inp in inputs:
          if inp.get("type") not in ("path", "git"):
              continue
          req = json.dumps({"type": inp["type"], "name": inp["name"], "value": inp.get("value"), "project": "flakes", "jobset": "smoke"})
          machine.log(
              f"by hand, {inp['name']}: "
              + machine.succeed(f"echo '{req}' | runuser -u hydra -- env {envline} {fetchInput} 2>&1; echo rc=$?")
          )
          machine.log(
              f"in the evaluator's namespaces, {inp['name']}: "
              + machine.succeed(f"echo '{req}' | nsenter -t {evalpid} -m -p -- runuser -u hydra -- env {envline} {fetchInput} 2>&1; echo rc=$?")
          )

      push("two")
      with machine.nested("6. the builds run and report to Forgejo"):
          deadline = time.time() + 900
          while time.time() < deadline:
              if sql("SELECT count(*) FROM builds WHERE finished = 1 AND buildstatus = 0;") == "4":
                  break
              # An evaluation that cannot fetch its inputs never produces a
              # build: stop waiting once the evaluator has said so for a while.
              if time.time() > deadline - 720 and "could not fetch its inputs" in machine.succeed(
                  "journalctl -u hydra-evaluator --no-pager | tail -n 6"
              ):
                  break
              time.sleep(10)
          else:
              machine.execute("journalctl -u hydra-evaluator -u hydra-queue-runner -u hydra-builder -u hydra-notify --no-pager | tail -n 200")
              machine.log("jobsets: " + sql("SELECT name, errormsg FROM jobsets;"))
              jobset = json.loads(machine.succeed("curl -fsS -H 'Accept: application/json' http://127.0.0.1:8121/jobset/flakes/smoke"))
              machine.log("fetcherrormsg: " + str(jobset.get("fetcherrormsg")))
              raw = jobset.get("inputs", {})
              inputs = list(raw.values()) if isinstance(raw, dict) else list(raw)
              machine.log("inputs: " + str(inputs))
              envline = machine.succeed("systemctl show -p Environment --value hydra-evaluator.service").strip()
              evalpid = machine.succeed("systemctl show -p MainPID --value hydra-evaluator.service").strip()
              for inp in inputs:
                  if inp.get("type") not in ("path", "git"):
                      continue
                  req = json.dumps({"type": inp["type"], "name": inp["name"], "value": inp.get("value"), "project": "flakes", "jobset": "smoke"})
                  machine.log(
                      f"by hand, {inp['name']}: "
                      + machine.succeed(f"echo '{req}' | runuser -u hydra -- env {envline} {fetchInput} 2>&1; echo rc=$?")
                  )
                  machine.log(
                      f"in the evaluator's namespaces, {inp['name']}: "
                      + machine.succeed(f"echo '{req}' | nsenter -t {evalpid} -m -p -- runuser -u hydra -- env {envline} {fetchInput} 2>&1; echo rc=$?")
                  )
              machine.log("builds: " + sql("SELECT id, finished, buildstatus FROM builds;"))
              raise Exception("four successful builds did not appear in 15 minutes")
          # The status is posted after the build finished: wait for it.
          for rev in pushed:
              deadline = time.time() + 120
              while True:
                  status = api(test_token, f"repos/testuser/smoke-flake/commits/{rev}/status?limit=50")
                  if '"state":"success"' in status or time.time() > deadline:
                      break
                  time.sleep(3)
              assert '"state":"success"' in status, f"no success status for {rev}: {status[:300]}"

      with machine.nested("7. the evaluator cannot see the secrets"):
          hidden = machine.succeed("systemctl show hydra-server -p InaccessiblePaths --value").strip()
          evaluator = machine.succeed("systemctl show hydra-evaluator -p InaccessiblePaths --value").strip()
          assert "/var/lib/hydra/secrets" in evaluator, "evaluator must hide the secrets directory"
          machine.log("server namespace: " + hidden)

      gauges = "/var/lib/prometheus-node-exporter/textfile_collectors/hydra.prom"

      def collect():
          # One start of the collector (a oneshot unit, so `systemctl start`
          # waits) writes every gauge; five starts in ten seconds hit its start limit.
          machine.succeed(f"rm -f {gauges} && systemctl start hydra-metrics.service")

      def gauge(name):
          return machine.succeed(f"grep '^{name} ' {gauges}").strip()

      with machine.nested("8. the gauges read the database"):
          collect()
          healthy = {
              "hydra_jobsets_with_error": "0",
              "hydra_builds_unfinished": "0",
              "hydra_builds_failed_last_24h": "0",
              "hydra_queue_runner_rest_up": "1",
          }
          for name, want in healthy.items():
              got = gauge(name)
              assert got == f"{name} {want}", f"{got}, not {want}"
          age = int(gauge("hydra_last_evaluation_age_seconds").split()[1])
          assert age >= 0, f"evaluation age reads {age}"
          sql(
              "UPDATE builds SET buildstatus = 1 WHERE id = (SELECT min(id) FROM builds);"
              " UPDATE jobsets SET errormsg = 'planted' WHERE name = 'smoke';"
          )
          try:
              collect()
              assert gauge("hydra_builds_failed_last_24h").endswith(" 1"), "a failed build raises the failed gauge"
              assert gauge("hydra_jobsets_with_error").endswith(" 1"), "a jobset error raises the jobset gauge"
          finally:
              sql(
                  "UPDATE builds SET buildstatus = 0 WHERE id = (SELECT min(id) FROM builds);"
                  " UPDATE jobsets SET errormsg = NULL WHERE name = 'smoke';"
              )
          collect()
          assert gauge("hydra_jobsets_with_error").endswith(" 0"), "the restored jobset reads healthy"

      with machine.nested("9. stopping the evaluator is not a failure"):
          since = machine.succeed("date '+%Y-%m-%d %H:%M:%S'").strip()
          machine.succeed("systemctl restart hydra-evaluator.service")
          alerts = machine.succeed(
              f"journalctl -u hydra-evaluator.service --since '{since}' --no-pager | grep -c 'OnFailure' || true"
          ).strip()
          assert alerts == "0", "a stopped evaluator fired the failure alert"

      with machine.nested("10. a failed dump leaves no file behind"):
          # The pool is a mount on the host; the VM has the directory only once
          # it is made (a unit with ReadWritePaths on a missing path dies at
          # step NAMESPACE).
          machine.succeed("mkdir -p /mnt/pool")
          machine.succeed("systemctl start hydra-backup.service")
          dump = f"/mnt/pool/backups/hydra/hydra-{machine.succeed('date +%Y-%m-%d').strip()}.dump"
          size = machine.succeed(f"stat -c %s {dump}").strip()
          assert int(size) > 0, "one non-empty dump after a successful run"
          execstart = machine.succeed("systemctl show -p ExecStart --value hydra-backup.service")
          script = execstart.split("path=", 1)[1].split(" ;", 1)[0].strip()
          machine.fail(f"runuser -u postgres -- env PGHOST=/nonexistent {script}")
          after = machine.succeed(f"stat -c %s {dump}").strip()
          left = machine.succeed("ls -A /mnt/pool/backups/hydra").strip()
          assert after == size, f"the failed run changed the dump: {size} to {after} bytes"
          assert ".part" not in left and "\n" not in left, f"the failed run left files: {left}"
    '';
}
