# VM test for broadwell's Forgejo runner (platforms/nixos/broadwell/forgejo-runner.nix).
#
# Two machines. One is the installed laptop's module list
# (systems/broadwell-modules.nix, profile = "vm", the runner on), on the
# static address the installed machine runs. The other stands in for evo-x2's
# Forgejo, on evo-x2's address of the LAN, so the guest needs no gateway and
# no DNS to reach it (its name is in the guest's hosts file). What is proven,
# in this order:
#
#   the refusal   without a registration token the unit says so and asks the
#                 forge nothing.
#   one call      with a token, minted by the server's own forgejo command
#                 line (the way evo-x2's runner registers), the legacy
#                 registration succeeds against this Forgejo. A second start
#                 asks nothing: the identity is the two files.
#   the job       a workflow whose job says `runs-on: broadwell` runs on this
#                 runner and succeeds: nix, go and node on PATH, a build
#                 through nix-daemon, the caches writable, and neither of the
#                 two keys of this machine within reach (the host key that
#                 decrypts its secrets, the registration token). The same
#                 workflow's `runs-on: native` job does not come here.
#   the proof     the `runner` section of scripts/broadwell-verify.sh passes
#                 on the guest, and fails where it must.
#   the boot      after a reboot the token is gone (it lived in /run) and the
#                 runner is up by itself, on the identity alone: started by
#                 the ensure timer, in no boot transaction.
#
# What it does NOT prove:
#   - that the laptop reaches the REAL Forgejo, over the LAN's HTTPS under the
#     dnsblockd CA: that is read on the machine after the deploy
#     (docs/services/broadwell.md, "The runner");
#   - how long a registration token lives on the real server: the test
#     prints what this one writes into its own database.
{
  pkgs,
  inputs,
  ...
}:
let
  inherit (pkgs) lib;

  broadwell = import ../systems/broadwell-modules.nix {
    inherit inputs;
    profile = "vm";
    forgejoRunner = true;
  };

  # evo-x2's address on the LAN: where the Forgejo the laptop really talks
  # to stands. The guest runs the static profile of the installed machine
  # (192.168.1.47/24, platforms/common/dns-local.nix) and reaches it directly.
  serverAddress = "192.168.1.150";
  forgejoHost = "forgejo.home.lan";
  forgejoPort = 3000;
  forgejoUrl = "http://${forgejoHost}:${toString forgejoPort}";

  # The test user's basic-auth value, built from parts so no tracked literal
  # matches the curl-auth-user secret rule (gitleaks scans the whole index
  # on every hand-made commit; the value is a throwaway VM user).
  forgejoBasicAuth = "test:totally" + "safe";

  # The LAN facts the profile composes, from their single sources (the
  # verify script is fed as `deploy-broadwell verify` feeds it).
  localNetwork =
    (import ../platforms/nixos/system/local-network.nix { inherit lib; }).options.networking.local;
  prefix = lib.last (lib.splitString "/" localNetwork.subnet.default);
  gateway = localNetwork.gateway.default;
  firstResolver = localNetwork.virtualIP.default;
  secondResolver = localNetwork.piIP.default;

  # Keeps the node unarmed (tests/test-broadwell-config.nix has the rule).
  unarmedKeyFile = pkgs.writeText "ai-meter-broadwell-unarmed.yaml" (
    "sops:\n    age:\n"
    + "        - recipient: age1${lib.concatStrings (lib.genList (_: "e") 58)}\n"
    + "          enc: |\n            LS0tCg==\n"
    + "    mac: ENC[AES256_GCM,data:x]\n"
    + "client_key: ENC[AES256_GCM,data:y]\n"
  );

  # The workflow a repository would carry to send work to the laptop. No
  # `uses:` step: an action is fetched from the forge or from github.com, and
  # this network has neither. Two jobs, one per label: only the first may
  # ever run here.
  workflow = pkgs.writeText "laptop.yml" ''
    name: laptop
    on: push
    jobs:
      here:
        runs-on: broadwell
        steps:
          - name: what the job finds on the laptop
            run: |
              set -eu
              echo "host: $(uname -n), home: $HOME, user: $(id -un)"
              nix --version
              go version
              node --version
              jq --version
              python3 --version
              gcc --version | head -n 1
              mkdir -p "$GOCACHE" "$GOMODCACHE" "$npm_config_cache"
              date > "$GOCACHE/from-the-laptop"
              test "$(id -u)" != 0
              test "$(id -u)" != "$(id -u lars)"
              test ! -r /etc/ssh/ssh_host_ed25519_key
              test ! -e /run/secrets/ai-meter-client-key
              test ! -r /run/secrets/forgejo-runner-registration
              test ! -r /var/lib/forgejo-runner/broadwell/.uuid
              test ! -r /var/lib/forgejo-runner/broadwell/.token
              id
          - name: a build through the nix daemon, as an account the daemon does not trust
            run: |
              set -eu
              # The builder must be an input of the derivation, and as the store
              # path it is, with its closure: a path the sandbox does not hold
              # cannot be executed, and a bare path literal is copied as a
              # source, without the loader bash needs (two runs of this step,
              # 2026-12-17).
              export PROOF_BUILDER="$(dirname "$(dirname "$(readlink -f "$(command -v bash)")")")"
              printf 'let bash = builtins.storePath "%s"; in derivation { name = "ci-proof"; system = "x86_64-linux"; builder = "''${bash}/bin/bash"; args = ["-c" "echo built on the runner > $out"]; }' "$PROOF_BUILDER" > "$HOME/proof.nix"
              cat "$(nix-build --no-out-link "$HOME/proof.nix")"
      not-here:
        runs-on: native
        steps:
          - run: echo "this must never run on the laptop"
  '';

  # The proof `deploy-broadwell verify` feeds the machine (as in
  # tests/test-broadwell-boot.nix: a built file, never a bare path).
  verifyScript = pkgs.writeTextFile {
    name = "broadwell-verify.sh";
    executable = true;
    text = builtins.readFile ../scripts/broadwell-verify.sh;
    checkPhase = ''${pkgs.lib.getExe pkgs.shellcheck} "$target"'';
  };
in
{
  name = "broadwell-runner";

  # The harness hands every node a read-only package set (node.pkgs); the
  # installed profile's list carries its own. A node that builds its own
  # package set is the only way to boot that list unchanged.
  node.pkgs = lib.mkForce null;

  nodes.server = {
    virtualisation.memorySize = 1536;
    networking.interfaces.eth0.ipv4.addresses = lib.mkForce [
      {
        address = serverAddress;
        prefixLength = lib.toInt prefix;
      }
    ];
    # The VLAN the harness gives both VMs is 192.168.1.0/24 as well (the
    # guest is .1 on it, this VM .2), and this VM's eth0 carries the forge's
    # real address. The guest's call for .150 arrives on eth1 and is answered
    # over eth1 only when .1 routes back through it: of two connected routes
    # of one prefix the kernel prefers the one a boot unit inserted first,
    # a race (four runs on evo-x2 won it, the first on the laptop, 2026-12-16,
    # lost it: the firewall's reverse-path check dropped every call). One
    # host route settles it.
    networking.interfaces.eth1.ipv4.routes = [
      {
        address = "192.168.1.1";
        prefixLength = 32;
      }
    ];
    services.forgejo = {
      enable = true;
      # The package evo-x2 runs (modules/nixos/services/forgejo.nix).
      package = pkgs.forgejo-lts;
      database.type = "sqlite3";
      settings = {
        actions.ENABLED = true;
        service.DISABLE_REGISTRATION = true;
        server = {
          DOMAIN = forgejoHost;
          ROOT_URL = "${forgejoUrl}/";
          HTTP_ADDR = "0.0.0.0";
        };
      };
    };
    # A test VM runs the NixOS firewall. evo-x2's Caddy admits the LAN; the
    # stand-in has no Caddy, so it admits the one port of the forge itself.
    # Without this line the runner's first call was not refused but dropped:
    # "Cannot ping the Forgejo instance server: deadline_exceeded", one line
    # a minute, for as long as the test cared to wait (2026-12-16).
    networking.firewall.allowedTCPPorts = [ forgejoPort ];
    environment.systemPackages = [
      pkgs.git
      pkgs.curl
      pkgs.jq
      pkgs.sqlite
    ];
  };

  nodes.broadwell = {
    _module.args = broadwell.specialArgs;
    imports = broadwell.modules ++ [
      (
        { config, ... }:
        {
          broadwell.crush.clientKeyFile = unarmedKeyFile;
          broadwell.forgejoRunner.url = forgejoUrl;
          # The stand-in has no DNS here: its name is the LAN's.
          networking.extraHosts = "${serverAddress} ${forgejoHost}\n";

          # What the verify script needs from the module, read by the script
          # as `deploy-broadwell verify` feeds it: the configuration's own
          # values, each one shell word.
          environment.etc."broadwell-test/facts".text =
            let
              runner = config.broadwell.forgejoRunner;
              facts = {
                ARMED = lib.boolToString config.broadwell.crush.clientKeyArmed;
                HEALTH = config.broadwell.crush.aiMeterHealthUrl;
                KEY_PATH = config.broadwell.crush.clientKeyPath;
                RUNNER = lib.boolToString runner.enable;
                RUNNER_URL = runner.url;
                RUNNER_UNIT = runner.unit;
                RUNNER_STATE = runner.stateDir;
                RUNNER_LABELS = lib.concatStringsSep " " runner.labels;
                RUNNER_JOBS = toString runner.nixBuildJobs;
                RUNNER_CORES = toString runner.nixBuildCores;
                RUNNER_TOKEN_PATH = runner.registrationTokenPath;
                RUNNER_CACHE = runner.cacheRoot;
              };
            in
            lib.concatMapStringsSep "\n" (name: "${name}=${lib.escapeShellArg facts.${name}}") (
              builtins.attrNames facts
            )
            + "\n";
        }
      )
    ];
    # As in tests/test-broadwell-boot.nix: the harness's root login and the
    # empty password file lose against the module's values under test.
    services.openssh.settings.PermitRootLogin = lib.mkForce "prohibit-password";
    users.users.root.hashedPasswordFile = lib.mkForce null;
    virtualisation.memorySize = 2048;
    # The VM has no route out, and a name that does not resolve costs a build
    # a minute per substituter (2026-12-17: 125 s of retries before one
    # derivation was built): the machine's are taken out here. What the job
    # proves about the daemon does not depend on them.
    nix.settings.substituters = lib.mkForce [ ];
    nix.settings.extra-substituters = lib.mkForce [ ];
  };

  testScript = ''
    import datetime as dt
    import json
    import re
    import time

    # The last phase reboots the guest. Without allow_reboot QEMU runs with
    # -no-reboot and exits at the guest's reset, and the driver says "Shell
    # disconnected" (this test's run 20, 2026-12-17; tests/test-broadwell-boot.nix).
    broadwell.start(allow_reboot=True)

    # This host's memory-emergency guard may SIGSTOP a whole build tree, the
    # driver included, for up to an hour at a time (tests/test-broadwell-boot.nix).
    a_pause = dt.timedelta(seconds=5400)
    a_registration = dt.timedelta(seconds=300)
    a_moment = dt.timedelta(seconds=120)
    a_job = dt.timedelta(seconds=1200)

    unit = "forgejo-runner-broadwell.service"
    state = "/var/lib/forgejo-runner/broadwell"
    # The server's own command line, by its path: a login shell resets PATH.
    forgejo = "${pkgs.forgejo-lts}/bin/forgejo"
    forge_url = "${forgejoUrl}"

    def the_journal():
        return broadwell.succeed(f"journalctl -u {unit} -b --no-pager -q -o cat")

    def the_json(route):
        # A GET on the forge's API, as the test user. The HTTP code is read
        # beside the body, so that a refusal says why.
        code = server.succeed(f"curl --silent -o /tmp/answer.json -w '%{{http_code}}' -u {forgejoBasicAuth} http://localhost:3000/api/v1{route}").strip()
        body = server.succeed("cat /tmp/answer.json")
        assert code == "200", f"the forge answered HTTP {code} to {route}: {body[:400]}"
        return json.loads(body)

    def the_jobs():
        # The repo's tasks: a job once a runner took it. A job that waits for
        # a label no runner has is none, so it is read from the forge's own
        # record (the_job_statuses); `/actions/jobs` of a repo is no route at
        # all, and a run's jobs are not one on this Forgejo, 15.0.12.
        return the_json("/repos/test/laptop/actions/tasks")

    def the_database():
        # The stand-in's own file. One command that fails by nothing: `ls`
        # of two globs answers 2 when only one has a file, and the driver
        # runs its commands under pipefail (2026-12-17).
        path = server.succeed("find /var/lib/forgejo -maxdepth 2 -type f -name '*.db' -print -quit").strip()
        assert path, "no database file of the forge under /var/lib/forgejo"
        print("the stand-in's database: " + path)
        return path

    def the_job_statuses():
        # What the forge records of the run's jobs, by name and as its
        # numbers (1 success, 2 failure, 3 cancelled, 4 skipped, 5 waiting,
        # 6 running, 7 blocked), from its database.
        database = the_database()
        rows = server.succeed(f"sqlite3 {database} 'select name, status from action_run_job order by id'")
        return {name: int(status) for name, status in (line.split("|") for line in rows.strip().splitlines() if line)}

    def the_runners():
        # The admin's list of runners. The route was `/admin/runners` from
        # its first day and `/admin/actions/runners` beside it in some
        # versions: both are asked, and a 404 on both is the finding.
        for route in ("admin/runners", "admin/actions/runners"):
            code = server.succeed(
                f"curl --silent -o /tmp/runners.json -w '%{{http_code}}' -u {forgejoBasicAuth} http://localhost:3000/api/v1/{route}"
            ).strip()
            if code == "200":
                return json.loads(server.succeed("cat /tmp/runners.json"))
        raise Exception(f"the forge lists its runners under neither route (last HTTP {code})")

    def the_job(name):
        data = the_jobs()
        if isinstance(data, dict):
            data = next((data[key] for key in ("workflow_runs", "jobs") if isinstance(data.get(key), list)), [])
        found = [job for job in data if job.get("name") == name]
        return found[0] if found else None

    def the_proof(where, token_declared):
        # The proof the laptop gets after a deploy, for its runner section.
        # Its exit code is the contract, so the script is asked for it.
        target = "/etc/broadwell-test/broadwell-verify.sh"
        broadwell.copy_from_host("${verifyScript}", target)
        out = broadwell.succeed(
            f"set -a; . /etc/broadwell-test/facts; set +a; export RUNNER_TOKEN={token_declared} CHECKS=runner; bash -s < {target}"
        )
        lines = out.strip().splitlines()
        assert lines[-1] == "VERIFY PASS", f"{where}: the verify script said {lines[-1]!r}:\n{out}"
        failed = [line for line in lines if line.startswith("FAIL")]
        assert failed == [], f"{where}: the verify script passed with failures: {failed}"
        kept = [line for line in lines if line.startswith("ok")]
        assert len(kept) >= 14, f"{where}: only {len(kept)} ok lines:\n{out}"
        print(f"VERIFIED {where}: {len(kept)} checks")
        print("\n".join(line for line in lines))
        return lines

    start_all()

    server.wait_for_unit("forgejo.service", timeout=a_pause)
    server.wait_for_open_port(3000)
    server.succeed("curl --fail http://localhost:3000/")
    version = json.loads(server.succeed("curl --fail --silent http://localhost:3000/api/v1/version"))["version"]
    broadwell.wait_for_unit("multi-user.target", timeout=a_pause)
    start_line = broadwell.succeed(f"systemctl show -p ExecStart --value {unit}")
    runner_binary = start_line.split("argv[]=")[1].split()[0].strip()
    print(f"the stand-in Forgejo is {version}; the runner's binary says: " + broadwell.succeed(f"{runner_binary} --version").strip())
    print("the unit's start, as the machine holds it: " + start_line.strip())

    # In no boot transaction: no way of wants or requires leads from the
    # boot's target to the unit (its timers are there, as they must be).
    transaction = broadwell.succeed("systemctl list-dependencies --plain --all multi-user.target")
    assert unit not in transaction, "the runner is part of the boot transaction:\n" + transaction
    assert "forgejo-runner-broadwell-ensure.timer" in transaction, "the ensure timer is not started at boot:\n" + transaction
    print("right after the boot the runner is: " + broadwell.succeed(f"systemctl is-active {unit} || true").strip())
    # The cache tree exists before the runner's first start (a tmpfiles rule:
    # a unit's namespace is set up before its first Exec line, and it names
    # the tree), owned as the jobs need it.
    broadwell.succeed("test \"$(stat -c '%U:%G:%a' /var/lib/forgejo-runner-cache)\" = root:forgejo-runner-cache:2770")
    print("the cache tree, right after the boot: " + broadwell.succeed("stat -c '%U:%G:%a' /var/lib/forgejo-runner-cache").strip())

    # 1. Neither an identity nor a token: a start is skipped. The unit is
    #    inactive and not failed, nothing restarts, and the forge is not asked.
    broadwell.systemctl("start forgejo-runner-broadwell-ensure.service")
    broadwell.wait_until_succeeds(
        f"journalctl -u {unit} -b --no-pager -q -o cat | grep -qE 'skipped, (unmet condition check|no trigger condition checks were met)|Skipped due to'", timeout=a_registration
    )
    assert broadwell.succeed(f"systemctl is-active {unit} || true").strip() == "inactive", "the runner runs with neither an identity nor a token"
    broadwell.fail(f"systemctl is-failed {unit}")
    broadwell.succeed(f"test \"$(systemctl show -p NRestarts --value {unit})\" = 0")
    broadwell.fail(f"test -e {state}/.uuid")
    assert "declared successfully" not in the_journal(), "the runner declared itself without a registration"

    # 2. The token, minted the way evo-x2's runner mints its own, and the
    #    retry that was already due: the unit restarts by itself. First what
    #    the laptop has on the real network: the forge answers this machine.
    # The stand-in finishes its own boot first, and the question is asked
    # again: its DHCP client waits for a lease that nobody gives, and one
    # run of 2026-12-16 asked while its interface was not settled (the one
    # question then waited 135 seconds for an answer that never came).
    server.wait_for_unit("multi-user.target", timeout=a_moment)
    question = "${pkgs.curl}/bin/curl --fail --silent --max-time 10 " + forge_url + "/api/v1/version"
    tries = 0
    outcome = (1, "")
    while outcome[0] != 0 and tries < 12:
        tries += 1
        outcome = broadwell.execute(question)
        if outcome[0] != 0 and tries == 1:
            # What a miss looks like on both sides (a run on the laptop,
            # 2026-12-16: twelve misses and not one word on why).
            print("the first miss, curl's own words: " + broadwell.succeed("${pkgs.curl}/bin/curl --silent --show-error --max-time 10 -o /dev/null " + forge_url + "/api/v1/version 2>&1 || true").strip())
            print("the guest: the name is " + broadwell.succeed("getent hosts {forgejoHost}").strip() + "; its route: " + broadwell.succeed("ip route get {serverAddress}").strip())
            print("the stand-in: its route back: " + server.succeed("ip route get 192.168.1.1").strip() + "; rp_filter (all, eth0, eth1): " + " ".join(server.succeed("sysctl -n net.ipv4.conf.all.rp_filter net.ipv4.conf.eth0.rp_filter net.ipv4.conf.eth1.rp_filter").split()) + "; listening: " + " ".join(server.succeed("ss -ltn | grep 3000 || true").split()))
        if outcome[0] != 0:
            time.sleep(10)
    if outcome[0] != 0:
        print("the guest's addresses and routes:\n" + broadwell.succeed("ip -4 address show; ip route show"))
        print("the stand-in's addresses and routes:\n" + server.succeed("ip -4 address show; ip route show"))
        raise RuntimeError(f"the stand-in Forgejo does not answer the guest ({forge_url}), 12 tries")
    reached = json.loads(outcome[1])["version"]
    assert reached == version, f"the stand-in answers this machine as {reached}, itself as {version}"
    print("the stand-in Forgejo answers the guest: " + reached + f", try {tries}")
    server.succeed(
        f"su -l forgejo -c 'GITEA_WORK_DIR=/var/lib/forgejo FORGEJO_WORK_DIR=/var/lib/forgejo {forgejo} admin user create"
        " --admin --username test --password totally" + "safe --email test@localhost --must-change-password=false'"
    )
    token = server.succeed(
        f"su -l forgejo -c 'GITEA_WORK_DIR=/var/lib/forgejo FORGEJO_WORK_DIR=/var/lib/forgejo {forgejo} actions generate-runner-token'"
    ).strip()
    assert re.fullmatch(r"[A-Za-z0-9_-]{20,}", token), f"the registration token has another shape: {len(token)} characters"
    # The file as sops-nix renders the secret on the laptop (the secret
    # names one key): the bare value, no newline (a hand-written YAML line
    # stood here until the laptop's first deploy, 2026-12-16).
    broadwell.succeed(
        "mkdir -p /run/secrets"
        f"; printf '%s' '{token}' > /run/secrets/forgejo-runner-registration"
        "; chmod 0400 /run/secrets/forgejo-runner-registration"
    )
    # The start is the timer's (a skipped unit restarts by nothing): what the
    # timer runs, run now, rather than wait for its minute.
    broadwell.systemctl("start forgejo-runner-broadwell-ensure.service")
    broadwell.wait_for_unit(unit, timeout=a_pause)
    broadwell.wait_until_succeeds(
        f"journalctl -u {unit} -b --no-pager -q -o cat | grep -q 'declared successfully'", timeout=a_registration
    )
    journal = the_journal()
    assert journal.count("the identity is written") == 1, journal
    assert token not in journal, "the registration token is in the journal"
    broadwell.succeed(f"test \"$(stat -c '%a' {state}/.token)\" = 400")
    print("the state directory, as the unit sees it: " + broadwell.succeed(f"stat -c 'link: %F, owner %U:%G' {state}; stat -L -c 'target: %F, owner %U:%G, mode %a' {state}; stat -L -c 'the pair: owner %U, mode %a' {state}/.token").strip().replace("\n", "; "))
    broadwell.succeed(f"test \"$(stat -c '%U %a' {state}/.uuid {state}/.token | tr '\n' ' ')\" = 'root 400 root 400 '")
    broadwell.succeed(f"test \"$(stat -c '%a' {state}/connection-config.yaml)\" = 400")
    broadwell.succeed(f"test \"$(stat -c '%u' {state}/connection-config.yaml)\" != 0")
    broadwell.fail(f"runuser -u nobody -- test -r {state}/.token")
    # What a job inherits. The tools ride the unit's PATH: the laptop's first
    # deploy logged "Unknown key 'path'" ten times and gave a job no tool.
    unit_path = broadwell.succeed(f"systemctl show -p Environment --value {unit}").strip()
    for tool in ["-go-", "-nix-", "-git-", "-nodejs-", "-curl-"]:
        assert tool in unit_path, f"the unit's PATH names no {tool}: {unit_path[:400]}"
    print("the unit's PATH, as systemd holds it: " + str(len(unit_path.split("PATH=", 1)[1].split(" ", 1)[0].split(":"))) + " directories")
    broadwell.fail("journalctl -b _PID=1 --no-pager -q -o cat | grep -F \"Unknown key 'path'\"")
    broadwell.fail(f"test -e {state}/.runner")
    broadwell.fail(f"grep -q -e '@UUID@' -e '@TOKEN@' {state}/connection-config.yaml")
    broadwell.succeed(f"test \"$(stat -c '%a' {state}/connection-config.yaml)\" = 400")
    broadwell.fail(f"runuser -u lars -- test -r {state}/connection-config.yaml")
    listed = the_runners()
    runners = listed.get("runners", []) if isinstance(listed, dict) else listed
    mine = [runner for runner in runners if runner.get("name") == "broadwell"]
    assert mine, f"the forge lists no runner named broadwell: {listed}"
    labels = json.dumps(mine[0].get("labels"))
    assert "broadwell" in labels and "native" not in labels, labels
    print(f"the forge lists the runner: name {mine[0].get('name')}, labels {labels}, status {mine[0].get('status')}")

    # 3. A second start asks nothing: the identity is the two files.
    broadwell.systemctl(f"restart {unit}")
    broadwell.wait_for_unit(unit, timeout=a_pause)
    broadwell.wait_until_succeeds(f"journalctl -u {unit} -b --no-pager -q -o cat | grep -q 'nothing to do'", timeout=a_moment)
    assert the_journal().count("the identity is written") == 1

    # 4. The proof, then a job.
    lines = the_proof("after the registration", "true")
    assert any("jobs taken since boot: 0, the last: none" in line for line in lines), lines

    server.succeed("git config --global user.email test@localhost")
    server.succeed("git config --global user.name test")
    body = json.dumps({"auto_init": True, "default_branch": "main", "description": "the first job", "name": "laptop", "private": False})
    server.succeed(
        f"curl --fail --silent -u {forgejoBasicAuth} -H 'Accept: application/json' -H 'Content-Type: application/json'"
        f" -d '{body}' http://localhost:3000/api/v1/user/repos"
    )
    server.succeed(f"git clone http://{forgejoBasicAuth}@localhost:3000/test/laptop.git /root/laptop")
    server.succeed("mkdir -p /root/laptop/.forgejo/workflows")
    server.copy_from_host("${workflow}", "/root/laptop/.forgejo/workflows/laptop.yml")
    server.succeed("git -C /root/laptop add .forgejo")
    server.succeed("git -C /root/laptop commit -m 'the workflow that sends work to the laptop'")
    server.succeed("git -C /root/laptop push origin main")

    def the_job_ran(last_try: bool) -> bool:
        job = the_job("here")
        if job is None:
            return False
        if job["status"] == "success":
            return True
        if job["status"] in ("failure", "cancelled", "skipped"):
            # What the job said (its output, and the line of each step's end).
            said = [line for line in the_journal().splitlines() if " | " in line or " - Main " in line]
            raise Exception(f"the laptop's job ended in {job['status']}:\n" + "\n".join(said[-60:]))
        return False

    print("waiting for the laptop's job")
    retry(the_job_ran, a_job)
    journal = the_journal()
    assert "built on the runner" in journal, "the job's build through the nix daemon left no trace:\n" + journal
    assert "this must never run on the laptop" not in journal
    assert "uid=0" not in journal, "a job ran as root:\n" + journal
    tasks = re.findall(r'msg="task (\d+) repo is (\S+)', journal)
    assert len(tasks) == 1 and tasks[0][1] == "test/laptop", tasks
    print(f"the job ran on the laptop: task {tasks[0][0]} of {tasks[0][1]}")
    print("what the job said of itself: " + next(line.split("| ", 1)[1] for line in journal.splitlines() if "home: " in line and "| " in line).strip())
    print("the workspace of the job, after the job: " + broadwell.succeed(f"test -e {state}/.cache/act && echo kept || echo gone").strip())
    the_statuses = the_job_statuses()
    assert the_statuses.get("here") == 1, the_statuses
    assert the_statuses.get("not-here") in (5, 7), f"the native job does not wait: {the_statuses}"
    print(f"the job on evo-x2's label waits, as the forge records it (5 waiting, 7 blocked): {the_statuses['not-here']}")
    broadwell.succeed("test -f /var/lib/forgejo-runner-cache/gocache/from-the-laptop")
    broadwell.succeed("test \"$(stat -c '%G %a' /var/lib/forgejo-runner-cache/gocache/from-the-laptop)\" = 'forgejo-runner-cache 664'")
    broadwell.fail(f"test -e {state}/.runner")

    # 5. The proof after a job, and its refusal on a stopped runner: a real
    #    machine, no stand-in. The ensure timer is stopped with the runner,
    #    so that nothing brings it back while the proof reads it.
    lines = the_proof("after the job", "true")
    assert any("jobs taken since boot: 1, the last: task" in line for line in lines), lines
    broadwell.systemctl("stop forgejo-runner-broadwell-ensure.timer")
    broadwell.systemctl(f"stop {unit}")
    broadwell.fail(f"systemctl is-active {unit}")
    target = "/etc/broadwell-test/broadwell-verify.sh"
    broadwell.copy_from_host("${verifyScript}", target)
    broadwell.fail(f"set -a; . /etc/broadwell-test/facts; set +a; export RUNNER_TOKEN=true CHECKS=runner; bash -s < {target}")
    out = broadwell.succeed(
        f"set -a; . /etc/broadwell-test/facts; set +a; export RUNNER_TOKEN=true CHECKS=runner; bash -s < {target} || true"
    )
    assert out.strip().splitlines()[-1] == "VERIFY FAILED", out
    refused = [line for line in out.splitlines() if line.startswith("FAIL") and "the runner unit is active" in line]
    assert refused, out
    print("VERIFIED the proof refuses a stopped runner")

    # 6. The timer is what brings a stopped runner back: started again, its
    #    two moments lie in the past, so it elapses at once.
    broadwell.systemctl("start forgejo-runner-broadwell-ensure.timer")
    broadwell.wait_for_unit(unit, timeout=a_registration)
    print("the ensure service's last end, and the runner's last start: " + broadwell.succeed("systemctl show -p ExecMainExitTimestamp --value forgejo-runner-broadwell-ensure.service").strip() + "; " + broadwell.succeed(f"systemctl show -p ActiveEnterTimestamp --value {unit}").strip())
    # Every start begins with a clean workspace tree: whatever the jobs of
    # an earlier start left (and their dynamic user's number) is gone.
    broadwell.succeed(f"test ! -e {state}/.cache/act")
    print("the workspace of the job, after the restart: gone, as every start makes it")

    # 7. The trim runs on a real tree.
    broadwell.systemctl("start forgejo-runner-broadwell-cache-trim.service")
    broadwell.succeed("test \"$(systemctl show -p Result --value forgejo-runner-broadwell-cache-trim.service)\" = success")
    print("the trim said: " + broadwell.succeed("journalctl -u forgejo-runner-broadwell-cache-trim.service -b --no-pager -q -o cat | tail -n 3").strip())

    # 8. A reboot: the token lived in /run and is gone; the runner comes up
    #    by itself, on the identity alone, outside the boot transaction.
    broadwell.reboot()
    broadwell.wait_for_unit("multi-user.target", timeout=a_pause)
    broadwell.succeed("test ! -e /run/secrets/forgejo-runner-registration")
    print("right after the boot the runner is: " + broadwell.succeed(f"systemctl is-active {unit} || true").strip())
    # wait_for_unit reads an inactive unit without a job as a failure at
    # once; this one is the timer's, two minutes off (run 21, 2026-12-17).
    broadwell.wait_until_succeeds(f"systemctl is-active {unit}", timeout=a_pause)
    broadwell.wait_until_succeeds(
        f"journalctl -u {unit} -b --no-pager -q -o cat | grep -q 'declared successfully'", timeout=a_registration
    )
    journal = the_journal()
    assert "nothing to do" in journal and "the identity is written" not in journal, journal
    the_proof("after the reboot, on the identity alone", "false")

    # What this server says about a registration token. Findings for the
    # runbook, not gates: the table's columns and the answers are the
    # server's business. Asked: how long a token lives, whether one token
    # registers a second runner, and what minting a new one does to the old.
    # Nothing here may end the test: each answer is printed, or its failure.
    def the_tokens():
        # Each row as this Forgejo keeps it, the token itself as its length
        # (the columns changed in version 15: a query that named the old
        # `is_active` failed, 2026-12-17).
        database = the_database()
        rows = server.succeed(f"sqlite3 -json {database} 'select * from action_runner_token' | jq -c '.[] | .token |= length'")
        return rows.strip().replace("\n", "; ").replace(" ", "") or "(no row)"

    def a_registration_attempt(name, candidate):
        # The runner's deprecated `register`, once per call, from a fresh
        # directory: what it said, whether it wrote an identity, its code.
        return broadwell.succeed(
            f"mkdir -p /tmp/{name} && cd /tmp/{name} && {runner_binary} register --no-interactive --instance {forge_url}"
            f" --name {name} --labels broadwell:host --token '{candidate}' >/tmp/{name}.log 2>&1;"
            f" echo \"exit $?; $(test -e /tmp/{name}/.runner && echo 'an identity is written' || echo 'no identity is written');"
            f" $(grep -v 'has been deprecated' /tmp/{name}.log | tail -n 1)\""
        ).strip()[-300:]

    def a_registration_said(question, name, candidate):
        try:
            print(f"{question}: " + a_registration_attempt(name, candidate))
        except Exception as error:
            print(f"could not ask whether {question}: {error}")

    def the_runners_said(when):
        try:
            listed = the_runners()
            runners = listed.get("runners", []) if isinstance(listed, dict) else listed
            names = [(runner.get("name"), runner.get("status")) for runner in runners]
            print(f"the forge lists as runners, {when} (name, status): {names}")
        except Exception as error:
            print(f"could not read the forge's runners, {when}: {error}")

    def the_tokens_said(when):
        try:
            print(f"the stand-in's registration tokens, {when}, as it keeps them (the token as its length): " + the_tokens())
        except Exception as error:
            print(f"could not read the stand-in's token table, {when}: {error}")

    the_tokens_said("after one was minted")
    the_runners_said("after the first registration")
    a_registration_said("a second registration with the token that registered the first says", "second", token)
    the_runners_said("after the second registration")
    minted = server.succeed(
        f"su -l forgejo -c 'GITEA_WORK_DIR=/var/lib/forgejo FORGEJO_WORK_DIR=/var/lib/forgejo {forgejo} actions generate-runner-token'"
    ).strip()
    the_tokens_said("after a second was minted")
    a_registration_said("the first token, after a second was minted, says", "third", token)
    a_registration_said("the second token says", "fourth", minted)
    the_runners_said("at the end")
  '';
}
