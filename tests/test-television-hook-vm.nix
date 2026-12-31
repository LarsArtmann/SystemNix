# VM test for services.television-hook: the real unit, started the way its
# timer starts it, on a booting system (tests/test-television-hook.nix reads
# the unit's shape and runs its script by hand).
#
# Neither reading saw the defect of the unit's first shape: as root without
# capabilities it could not open the 0600 key of another user, so the watch
# failed on each of its 127 runs under two generations, from 2026-12-21 10:49
# to 2026-12-22 17:58, while every line of its evaluation read well. Only
# systemd starting the unit proves what the unit can read, so this test starts
# it and reads what it printed:
#   1. The shape of the unit as systemd sees it: a user of its own, /home
#      closed, the host read-only, the two halves of the key as credentials.
#   2. The start of the timer reaches the network stage: a host that does not
#      answer is reported as such, the key is never named unreadable, and the
#      run ends well.
#   3. The control that makes 2 mean something: the same key, handed to the
#      apply script in the unit's first shape (root, no capabilities), is
#      not readable there.
#   4. to 9. The boot hook of the generation on a stand-in of the set: the
#      paths the hook names, an empty database where the set's browser keeps
#      its own, and the tools by their names on the PATH the hook sets. From
#      2026-12-18 to 2026-12-22 that hook mounted a copy of the system store
#      over /etc/ssl/certs and reported nothing wrong while the browser kept
#      refusing the page (the browser decides through its NSS database and
#      never read the copy), and no test saw it: one that read the unit or
#      the mount would have passed. So these legs read what the hook wrote
#      into the database, with the tool of that database, after a second
#      start, after the browser made its database anew, after a rotation of
#      the authority, where there is no database at all, and on a certificate
#      the hook cannot read. What they cannot
#      show is the browser of the set trusting it: that was read on the set
#      (docs/services/lg-tv.md, "The certificate of the dashboard").
#   10. to 15. The same hook for the second browser of the set, WebOS
#      Chromium, whose build opens no store of its home: the hook keeps the
#      authority in a store under that browser's data directory and writes the
#      flags file its launcher reads. Read the same way, and on a set where that
#      browser is not installed. The trust itself was read on the set on
#      2026-12-24 (docs/services/lg-tv.md, "WebOS Chromium").
#   16. to 19. The install step of that browser against a stand-in of the
#      set's install service (the real one exists on the set alone: its first
#      real run is the first bump of the pinned package), and the dashboard the
#      hook asks for at the first run of a boot: again while no launcher of the
#      browser is to be found, three times at the most, and nothing at a later
#      run. That the hook makes no directory of the browser under /tmp: the
#      launcher makes its own, and one made by root first stopped the browser
#      (2026-12-25).
#   20. to 22. The apply path: the real apply script against this stand-in,
#      over ssh, as the watch on evo-x2 runs it. Until 2026-12-26 its only
#      proofs were the two live applies. The compare names what a stale
#      stand-in lacks and writes nothing; the apply puts the files of the tree
#      there, starts the hook the way the boot does and reads a set that
#      carries what the tree carries; after it the compare is quiet and a
#      second apply changes nothing. The script pins the host key of the real
#      set, so the node presents a key made for the test and the legs run a
#      second build of the package whose pin is that key (the script takes its
#      files from a path its package exports). A session runs through a clean
#      environment with the PATH of the set, over its BusyBox tools: with the
#      PATH this system gives a session, every remote part ran on the tools of
#      this system and the service client was not found (2026-12-26). The same
#   run found the script reading two equal certificates as different on a
#   set whose openssl spells the label of a fingerprint in lower case.
#   23. and 24. The two ends of the apply path: a set that is off is named
#      as such and nothing is written; an apply that fails halfway names the
#      step and writes nothing past it, and one whose hook does not run is
#      not read as done. Before these legs a write that could not land ended
#      the script on an exit code with no word, and a set that could not be
#      read turned into twenty facts that read as missing.
#   25. and 26. The hwid CLI the tree carries for the set: a build of the
#      package with a file of the tool's shape puts it on the stand-in and
#      reads it back by its hash, names a stale one, and does not run it on a
#      machine that is no ARM; a build that carries none (a lock whose
#      hardware-identity input is older than the output) names the file the
#      set still holds and leaves it. The tool's real run is read on the set.
#   27. and 28. The same for btop: the binary and the launcher on the set's PATH
#      are put there, read back by their hashes, and a build that carries none
#      leaves both; the run behind the launcher is read on the set.
{
  pkgs,
  inputs,
  ...
}:
let
  hookModule =
    # The module reads the hardware-identity input (the hwid CLI of the set), so it gets the flake's inputs here.
    (import ../modules/nixos/services/television-hook.nix { inherit inputs; })
    .flake.nixosModules.television-hook;

  # The key as it is on evo-x2: a file of a user, 0600, not root's. The test
  # makes it after the boot and gives it to nobody.
  keySource = "/var/lib/television-hook-test/key";

  # The package the module builds (the same call), so that the test can name
  # the hook and the certificate of the generation in the guest.
  television = pkgs.callPackage ../pkgs/television.nix {
    src = ../pkgs/television;
    television = (import ../platforms/common/dns-local.nix).hostRecords.television;
    localNetworkModule = ../platforms/nixos/system/local-network.nix;
  };

  # The host key of the stand-in, made once: the ssh server of the node presents it, and a second build of the
  # package reads its fingerprint where the tree reads the real set's. The apply script takes its files from a path
  # its package exports, so nothing a caller sets can point it elsewhere.
  standinHostKey =
    pkgs.runCommand "television-standin-host-key" { nativeBuildInputs = [ pkgs.openssh ]; }
      ''
        ssh-keygen -q -t ed25519 -N "" -C standin -f key
        mkdir -p $out
        cp key key.pub $out/
        ssh-keygen -lf key.pub -E sha256 | awk '{print $2}' > $out/fingerprint
      '';
  standinSrc = pkgs.runCommand "television-standin-src" { } ''
    cp -r ${../pkgs/television} $out
    chmod -R u+w $out
    cp ${standinHostKey}/fingerprint $out/host-key.sha256
  '';
  televisionStandin = pkgs.callPackage ../pkgs/television.nix {
    src = standinSrc;
    television = (import ../platforms/common/dns-local.nix).hostRecords.television;
    localNetworkModule = ../platforms/nixos/system/local-network.nix;
  };

  # A file with the shape of the hwid the tree carries for the set (pkgs/television.nix, `hwidArmv7lStatic`): an
  # ELF of a 32-bit ARM machine and nothing that runs. The stand-in is no ARM machine, so legs 25 and 26 read that
  # the file arrives whole and is read back by its hash and that the tool is not run there; its first real run is
  # read on the set (docs/services/lg-tv.md, "The fingerprint of the set").
  fakeHwid = pkgs.runCommand "hwid-standin" { } ''
    mkdir -p $out/bin
    printf '\177ELF\001\001\001\000\000\000\000\000\000\000\000\000\002\000\050\000' > $out/bin/hwid
    echo "a stand-in for the tool, not the tool" >> $out/bin/hwid
  '';
  televisionStandinHwid = pkgs.callPackage ../pkgs/television.nix {
    src = standinSrc;
    television = (import ../platforms/common/dns-local.nix).hostRecords.television;
    localNetworkModule = ../platforms/nixos/system/local-network.nix;
    hwidArmv7lStatic = fakeHwid;
  };

  # The same for btop (pkgs/television.nix, `btopArmv7lStatic`): an ELF of a 32-bit ARM machine and nothing that
  # runs; its launcher comes from the package itself (pkgs/television/btop-run).
  fakeBtop = pkgs.runCommand "btop-standin" { } ''
    mkdir -p $out/bin
    printf '\177ELF\001\001\001\000\000\000\000\000\000\000\000\000\002\000\050\000' > $out/bin/btop
    echo "a stand-in for the tool, not the tool" >> $out/bin/btop
  '';
  televisionStandinBtop = pkgs.callPackage ../pkgs/television.nix {
    src = standinSrc;
    television = (import ../platforms/common/dns-local.nix).hostRecords.television;
    localNetworkModule = ../platforms/nixos/system/local-network.nix;
    btopArmv7lStatic = fakeBtop;
  };
in
{
  name = "television-hook-vm";

  nodes.machine = { lib, ... }: {
    imports = [ hookModule ];
    services.television-hook = {
      enable = true;
      # Nothing listens on port 22 of this node: the script's line for a set
      # that does not answer.
      host = "127.0.0.1";
      sshIdentity = keySource;
    };
    # The tools the hook of the set names by their bare names (it sets the PATH
    # of the set itself), and the two it needs for the browser's database.
    environment.systemPackages = with pkgs; [
      openssh
      iptables
      procps
      busybox
      nssTools
      openssl
      dropbear
    ];
    # The stand-in answers ssh from the apply legs (20 to 22) alone: the unit
    # is not wanted at boot, so leg 2 keeps its line for a set that does not
    # answer, and those legs start it. The key of root lies where the apply script writes it. Its host key is the one
    # made for the stand-in (standinHostKey), which the apply script compares against the pin of its files. The key
    # lies in the store, readable by all, and the server refuses such a file: the unit copies it to a place of its own
    # before it starts.
    #
    # A session runs as one on the set does: through a clean environment with the PATH of the set, where the legs
    # link its BusyBox tools and write its service client. The server forces it, because the PATH this system gives a
    # session wins over the one the configuration names (read in the stand-in test of 2026-12-26): with it every
    # remote part of the script ran on the tools of this system, and the client was not found.
    services.openssh = {
      enable = true;
      hostKeys = [
        {
          path = "/etc/ssh/standin_host_ed25519_key";
          type = "ed25519";
        }
      ];
      settings = {
        AuthorizedKeysFile = "/home/root/.ssh/authorized_keys";
        ForceCommand = "/run/current-system/sw/bin/env -i PATH=/usr/bin:/bin HOME=/home/root /run/current-system/sw/bin/busybox sh -c \"\$SSH_ORIGINAL_COMMAND\"";
      };
    };
    systemd.services.sshd = {
      wantedBy = lib.mkForce [ ];
      preStart = "install -m 600 ${standinHostKey}/key /etc/ssh/standin_host_ed25519_key";
    };
  };

  testScript = ''
    import re

    machine.start()
    machine.wait_for_unit("multi-user.target")

    key = "${keySource}"
    machine.succeed("mkdir -p " + key.rsplit("/", 1)[0])
    machine.succeed("ssh-keygen -q -t ed25519 -N \"\" -f " + key)
    machine.succeed("chown nobody:nogroup " + key + " " + key + ".pub")
    machine.succeed("chmod 600 " + key)

    with subtest("1. the shape of the unit as systemd sees it"):
        # systemctl show answers the credentials of a unit as "[unprintable]",
        # and the unit file carries one LoadCredential line per file: both are
        # read from the unit file itself.
        shape = machine.succeed(
            "systemctl show television-hook.service"
            " -p DynamicUser -p ProtectHome -p ProtectSystem -p CapabilityBoundingSet"
        )
        assert "DynamicUser=yes" in shape.splitlines(), shape
        assert "ProtectHome=yes" in shape.splitlines(), shape
        assert "ProtectSystem=strict" in shape.splitlines(), shape
        # No capability follows the sign.
        assert "CapabilityBoundingSet=" in shape.splitlines(), shape
        unit_file = machine.succeed("systemctl cat television-hook.service")
        assert "LoadCredential=ssh_key:" + key + "\n" in unit_file, unit_file
        assert "LoadCredential=ssh_key.pub:" + key + ".pub\n" in unit_file, unit_file

    with subtest("2. the start of the timer reaches the network stage"):
        machine.succeed("systemctl start television-hook.service")
        # "log" is the driver's own logger, so the journal is read into another name.
        run_log = machine.succeed("journalctl -u television-hook.service --no-pager -o cat")
        assert "cannot read the key" not in run_log, run_log
        assert "does not answer" in run_log, run_log
        assert machine.succeed("systemctl show television-hook.service -p Result --value").strip() == "success"

    with subtest("3. control: the first shape of the unit cannot read this key"):
        # The apply script of the generation, read from the unit's own script.
        exec_start = machine.succeed("systemctl show -p ExecStart --value television-hook.service")
        compare_match = re.search(r"path=([^ ;]+)", exec_start)
        assert compare_match, f"no path in the unit's ExecStart: {exec_start}"
        compare = compare_match.group(1)
        compare_text = machine.succeed("cat " + compare)
        apply_match = re.search(r'apply="\$\{TELEVISION_APPLY-([^}]+)\}"', compare_text)
        assert apply_match, f"no apply script named in the unit's script: {compare_text[:400]}"
        apply = apply_match.group(1)
        first_shape = machine.succeed(
            "systemd-run --quiet --wait --pipe --collect"
            " -p ProtectHome=read-only -p ProtectSystem=full -p CapabilityBoundingSet="
            " -p NoNewPrivileges=yes"
            # The script's refusal goes to stderr, which a succeed() does not return.
            " " + apply + " --check --host 127.0.0.1 --identity " + key + " 2>&1 || true"
        )
        assert "cannot read the key" in first_shape, first_shape

    # The stand-in of the set: the hook and the certificate of the generation where the set keeps them, and an
    # empty database where its browser keeps its own, owned as the set's browser owns it.
    share = "${television}/share/television"
    hook_dir = "/var/lib/webosbrew/init.d"
    ca_file = "/var/lib/webosbrew/systemnix/dnsblockd-ca.pem"
    hook_run_log = "/var/lib/webosbrew/systemnix/hook.log"
    nssdb = "/mnt/lg/cache/webbrowser/chrome/nssdb"
    pristine = "/var/lib/webbrowser-pristine"
    machine.succeed(
        "mkdir -p /var/lib/webosbrew/systemnix " + hook_dir + " " + nssdb + " " + pristine
    )
    machine.succeed("cp " + share + "/50-systemnix " + hook_dir + "/50-systemnix && chmod 755 " + hook_dir + "/50-systemnix")
    machine.succeed("cp " + share + "/dnsblockd-ca.pem " + ca_file + " && chmod 644 " + ca_file)
    machine.succeed("certutil -N -d sql:" + nssdb + " --empty-password")
    machine.succeed("chown 6429:5000 " + nssdb + " " + nssdb + "/cert9.db " + nssdb + "/key4.db " + nssdb + "/pkcs11.txt")
    machine.succeed("cp -a " + nssdb + " " + pristine + "/nssdb")
    # The hook sets the PATH of the set (/sbin:/usr/sbin:/bin:/usr/bin), where the set keeps its BusyBox tools; on this
    # system those directories hold sh and env alone, so every tool a hook of this tree names is linked there first.
    for tool in [
        "date",
        "cut",
        "iptables",
        "pidof",
        "tr",
        "grep",
        "mkdir",
        "sleep",
        "openssl",
        "certutil",
        "stat",
        "chown",
        "chmod",
        "umount",
        "mountpoint",
        "rm",
        "cp",
        "cat",
        "ln",
        "mount",
    ]:
        machine.succeed(f"ln -s \"$(command -v {tool})\" /usr/bin/{tool}")

    tree_fingerprint = machine.succeed(
        "openssl x509 -noout -fingerprint -sha256 -in " + share + "/dnsblockd-ca.pem"
    ).strip()

    starts = [0]

    def start_hook(shell):
        # start_hook("run-parts" | "sh"): the way the boot of the set starts it (run-parts takes the shebang), or
        # under BusyBox's sh, the shell of the set. The hook writes its own words into hook.log, so what run-parts or
        # the shell print must be nothing. The words in hook.log are read by assert_log_clean, after what the start
        # wrote into the database: a hook that wrote nothing there fails on that first.
        if shell == "run-parts":
            command = "busybox run-parts " + hook_dir
        else:
            command = "busybox sh " + hook_dir + "/50-systemnix"
        status, _ = machine.execute(command + " > /tmp/systemnix-hook.log 2>&1")
        words = machine.succeed("cat /tmp/systemnix-hook.log")
        assert status == 0 and words == "", (
            f"the hook ended with {status} and printed {words!r}; its log: "
            + machine.succeed("cat " + hook_run_log)
        )
        starts[0] += 1

    def assert_log_clean():
        # One line per start in hook.log and no other: an error of the hook lands there, and nothing else shows it.
        lines = machine.succeed("cat " + hook_run_log).splitlines()
        others = [line for line in lines if not line.startswith("== ")]
        assert len(lines) == starts[0] and not others, "hook.log: " + "\n".join(lines)

    def entry_fingerprint():
        return machine.succeed(
            "certutil -L -a -d sql:" + nssdb + " -n dnsblockd-CA | openssl x509 -noout -fingerprint -sha256 2>/dev/null"
        ).strip()

    def entry_count():
        return machine.succeed("certutil -L -d sql:" + nssdb + " | grep -c '^dnsblockd-CA ' || true").strip()

    def trust_line():
        return machine.succeed("certutil -L -d sql:" + nssdb + " | grep '^dnsblockd-CA ' || true").strip()

    def digests():
        return machine.succeed("sha256sum " + nssdb + "/cert9.db " + nssdb + "/key4.db")

    with subtest("4. the hook puts the authority into the browser's database, trusted as a CA"):
        assert entry_count() == "0", "the empty database already names the authority"
        start_hook("sh")
        assert entry_fingerprint() == tree_fingerprint, entry_fingerprint()
        assert entry_count() == "1", entry_count()
        assert trust_line().split()[-1] == "C,,", trust_line()
        owner = machine.succeed("stat -c %u:%g " + nssdb + "/cert9.db " + nssdb + "/key4.db").split()
        assert owner == ["6429:5000", "6429:5000"], owner
        assert_log_clean()

    with subtest("5. a second start writes nothing"):
        written = digests()
        start_hook("run-parts")
        assert digests() == written, "the database changed at a start that had nothing to add"
        assert entry_fingerprint() == tree_fingerprint
        assert_log_clean()

    with subtest("6. a database the browser made anew gets the entry back"):
        # The set's browser unpacks its own database again when its version changes: the entry is gone then.
        machine.succeed("cp -a " + pristine + "/nssdb/. " + nssdb + "/")
        assert entry_count() == "0"
        start_hook("run-parts")
        assert entry_fingerprint() == tree_fingerprint, entry_fingerprint()
        assert_log_clean()

    with subtest("7. a rotation of the authority replaces the entry"):
        machine.succeed(
            "openssl req -x509 -newkey rsa:2048 -nodes -keyout /tmp/other-key.pem -out /tmp/other-ca.pem"
            " -subj /CN=other-CA -days 2 > /dev/null 2>&1"
        )
        other = machine.succeed("openssl x509 -noout -fingerprint -sha256 -in /tmp/other-ca.pem").strip()
        assert other != tree_fingerprint
        machine.succeed("cp /tmp/other-ca.pem " + ca_file)
        start_hook("sh")
        assert entry_fingerprint() == other, entry_fingerprint()
        assert entry_count() == "1", "two entries carry the name: " + entry_count()
        machine.succeed("cp " + share + "/dnsblockd-ca.pem " + ca_file)
        start_hook("run-parts")
        assert entry_fingerprint() == tree_fingerprint, entry_fingerprint()
        assert entry_count() == "1"
        assert_log_clean()

    with subtest("8. without a database the hook makes none"):
        machine.succeed("mv " + nssdb + " /var/lib/webbrowser-aside")
        start_hook("sh")
        assert machine.succeed("test -e " + nssdb + " && echo there || echo absent").strip() == "absent"
        machine.succeed("mv /var/lib/webbrowser-aside " + nssdb)
        start_hook("run-parts")
        assert entry_fingerprint() == tree_fingerprint
        assert_log_clean()

    with subtest("9. a certificate the hook cannot read leaves the entry alone"):
        machine.succeed("echo not-a-certificate > " + ca_file)
        written = digests()
        start_hook("sh")
        assert entry_fingerprint() == tree_fingerprint, entry_fingerprint()
        assert digests() == written, "the database changed at a start whose certificate could not be read"
        machine.succeed("cp " + share + "/dnsblockd-ca.pem " + ca_file)
        assert_log_clean()

    # The second browser of the set, WebOS Chromium: the block of the hook after the first browser's (2026-12-24).
    # Its build opens no store of its home, so the hook keeps the authority in a store under the browser's data
    # directory and writes the flags file its launcher reads; the file sits in the app's directory, lasts over a restart of the set
    # and is gone after an update of the app until the next run. Nothing of the browser is made under /tmp by the hook.
    browser2 = "/media/developer/apps/usr/palm/applications/io.github.sarahahzub.chromium"
    nssdb2 = browser2 + "/data/.pki/nssdb"
    flags_file = browser2 + "/browser.flags"
    browser_tmp = "/tmp/io.github.sarahahzub.chromium"
    flags_want = "--neva-certificates-path=" + nssdb2 + " --remote-debugging-port=9222 --remote-debugging-address=127.0.0.1"

    def second_fingerprint():
        return machine.succeed(
            "certutil -L -a -d sql:" + nssdb2 + " -n dnsblockd-CA | openssl x509 -noout -fingerprint -sha256 2>/dev/null"
        ).strip()

    def second_entry_count():
        return machine.succeed("certutil -L -d sql:" + nssdb2 + " | grep -c '^dnsblockd-CA ' || true").strip()

    def second_digests():
        return machine.succeed("sha256sum " + nssdb2 + "/cert9.db " + nssdb2 + "/key4.db")

    def flags_line():
        return machine.succeed("cat " + flags_file + " 2>/dev/null || echo none").strip()

    with subtest("10. without the second browser the hook writes no flags file and makes no store"):
        machine.succeed("mkdir -p /media/developer/apps/usr/palm/applications")
        start_hook("sh")
        assert flags_line() == "none", flags_line()
        assert machine.succeed("test -e " + browser2 + " && echo there || echo absent").strip() == "absent"
        assert_log_clean()

    with subtest("11. the hook gives the second browser a store with the authority and the flags the tree carries"):
        machine.succeed("mkdir -p " + browser2 + "/data && chown 6650:5000 " + browser2 + "/data")
        start_hook("run-parts")
        assert second_entry_count() == "1", second_entry_count()
        assert second_fingerprint() == tree_fingerprint, second_fingerprint()
        assert machine.succeed("certutil -L -d sql:" + nssdb2 + " | grep '^dnsblockd-CA '").split()[-1] == "C,,"
        owner = machine.succeed("stat -c %u:%g " + nssdb2 + "/cert9.db " + nssdb2 + "/key4.db " + nssdb2 + "/pkcs11.txt").split()
        assert owner == ["6650:5000"] * 3, owner
        assert flags_line() == flags_want, flags_line()
        assert machine.succeed("stat -c %a:%u:%g " + flags_file).strip() == "644:0:0", "the launcher must be able to read the file"
        assert machine.succeed("test ! -e " + browser_tmp + " && echo absent || echo there").strip() == "absent", (
            "the hook made the directory of the browser under /tmp: the launcher makes its own, as the app's user"
        )
        assert_log_clean()

    with subtest("12. a second start writes nothing into the store and writes a removed flags file again"):
        written = second_digests()
        machine.succeed("rm " + flags_file)
        start_hook("sh")
        assert second_digests() == written, "the store changed at a start that had nothing to add"
        assert flags_line() == flags_want, flags_line()
        assert second_entry_count() == "1"
        assert_log_clean()

    with subtest("13. a rotation of the authority replaces the entry of the second browser too"):
        machine.succeed("cp /tmp/other-ca.pem " + ca_file)
        other = machine.succeed("openssl x509 -noout -fingerprint -sha256 -in " + ca_file).strip()
        start_hook("run-parts")
        assert second_fingerprint() == other, second_fingerprint()
        assert second_entry_count() == "1", "two entries carry the name: " + second_entry_count()
        machine.succeed("cp " + share + "/dnsblockd-ca.pem " + ca_file)
        start_hook("sh")
        assert second_fingerprint() == tree_fingerprint, second_fingerprint()
        assert second_entry_count() == "1"
        assert_log_clean()

    with subtest("14. a certificate the hook cannot read leaves the second browser's store alone"):
        machine.succeed("echo not-a-certificate > " + ca_file)
        written = second_digests()
        start_hook("sh")
        assert second_fingerprint() == tree_fingerprint, second_fingerprint()
        assert second_digests() == written, "the store changed at a start whose certificate could not be read"
        machine.succeed("cp " + share + "/dnsblockd-ca.pem " + ca_file)
        assert_log_clean()

    with subtest("15. a store the browser lost is made again with the entry and the owner"):
        machine.succeed("mv " + browser2 + "/data/.pki /var/lib/webbrowser2-aside")
        start_hook("run-parts")
        assert second_fingerprint() == tree_fingerprint, second_fingerprint()
        owner = machine.succeed("stat -c %u:%g " + nssdb2 + "/cert9.db " + nssdb2 + "/key4.db").split()
        assert owner == ["6650:5000", "6650:5000"], owner
        assert_log_clean()

    # A stand-in of the set's client of its services: it keeps every call, and an install call unpacks a package
    # where the set keeps its apps (the real service exists on the set alone).
    luna_log = "/var/log/systemnix-luna.log"
    machine.succeed("cat > /usr/bin/luna-send <<'STANDIN'\n#!/bin/sh\nprintf '%s\\n' \"$*\" >> " + luna_log + "\ncase \"$*\" in\n  *com.webos.appInstallService/dev/install*)\n    package=$(printf '%s' \"$*\" | sed -n 's/.*\"ipkUrl\":\"\([^\"]*\)\".*/\\1/p')\n    mkdir -p /media/developer/apps && cd /media/developer/apps && ${pkgs.binutils}/bin/ar p \"$package\" fake-data.tar.gz | tar xzf - ;;\nesac\nSTANDIN")
    machine.succeed("chmod 755 /usr/bin/luna-send")
    app_id = "io.github.sarahahzub.chromium"
    fake_app = "/tmp/fake-app/usr/palm/applications/" + app_id
    machine.succeed("mkdir -p " + fake_app)
    machine.succeed("echo '{\"id\": \"" + app_id + "\", \"version\": \"1.1.39\"}' > " + fake_app + "/appinfo.json")
    machine.succeed("tar czf /tmp/fake-data.tar.gz -C /tmp/fake-app . && ${pkgs.binutils}/bin/ar rc /tmp/fake.ipk /tmp/fake-data.tar.gz")
    machine.succeed("rm -f " + luna_log)
    calls = "cat " + luna_log + " 2>/dev/null | grep -c . || true"

    def install(want):
        return machine.succeed(
            "SYSTEMNIX_INSTALL_WAIT=4 sh -s /tmp/fake.ipk " + want + " < " + share + "/install-browser.sh"
        ).strip()

    with subtest("16. the install step asks the service of the set once, reads the version back and asks nothing more"):
        assert install("1.1.39") == "installed 1.1.39 after 0 s"
        assert machine.succeed(calls).strip() == "1", machine.succeed("cat " + luna_log)
        assert '"ipkUrl":"/tmp/fake.ipk"' in machine.succeed("cat " + luna_log)
        assert install("1.1.39") == "already at 1.1.39"
        assert machine.succeed(calls).strip() == "1", "a second call for a version the set already names"
        assert_log_clean()

    with subtest("17. a version the package does not carry, and a package that is not there, end with a failure"):
        status, words = machine.execute("SYSTEMNIX_INSTALL_WAIT=4 sh -s /tmp/fake.ipk 9.9.9 < " + share + "/install-browser.sh")
        assert status != 0 and "still at 1.1.39" in words, words
        status, words = machine.execute("sh -s /tmp/gone.ipk 1.1.40 < " + share + "/install-browser.sh")
        assert status != 0 and "no package at /tmp/gone.ipk" in words, words

    launches = "cat " + luna_log + " 2>/dev/null | grep -c 'com.webos.applicationManager/launch' || true"
    machine.succeed("rm -f " + luna_log)

    def launches_now():
        return int(machine.succeed(launches).strip())

    def wait_launches(want, seconds):
        # True when the count of asks reaches want within the seconds, waited on the clock of the guest: five
        # seconds of sleep a round, each round a read of its own (thirty polls of a second once closed the window
        # before the second ask, forty seconds after the first).
        for _ in range(max(1, seconds // 5)):
            if launches_now() >= want:
                return True
            machine.succeed("sleep 5")
        return launches_now() >= want

    with subtest("18. at the first run of a boot with no launcher of the browser in sight the hook asks three times, at the most"):
        machine.succeed("rm -f /tmp/systemnix-hook-ran")
        start_hook("run-parts")
        assert wait_launches(1, 40), "the first ask comes twenty seconds after the run: " + str(launches_now())
        assert "https://tv.home.lan" in machine.succeed("grep 'com.webos.applicationManager/launch' " + luna_log)
        assert wait_launches(2, 60), "the second ask is forty seconds after the first: " + str(launches_now())
        assert wait_launches(3, 60), "the third ask is forty seconds after the second: " + str(launches_now())
        machine.succeed("sleep 50")
        assert launches_now() == 3, "a fourth ask: " + str(launches_now())

    with subtest("19. the directory that the launcher of the browser makes ends the asking, and a later run by hand asks for nothing"):
        machine.succeed("rm -f /tmp/systemnix-hook-ran " + luna_log)
        start_hook("run-parts")
        assert wait_launches(1, 40), "the first ask comes twenty seconds after the run: " + str(launches_now())
        # The launcher of the browser makes its directory under /tmp at its first line: that is what the hook reads.
        machine.succeed("mkdir -p " + browser_tmp + "/tmp")
        machine.succeed("sleep 80")
        assert launches_now() == 1, "asked again after the launcher's directory was there: " + str(launches_now())
        machine.succeed("rm -r " + browser_tmp)
        start_hook("sh")
        machine.succeed("sleep 24")
        assert launches_now() == 1, "a run by hand asked for the dashboard again"
        assert_log_clean()

    # The apply path, legs 20 to 22. The script pins the host key of the real set, and a stand-in cannot present it. So
    # the ssh server of this node presents a key made for the test, and the legs run a second build of the package
    # whose host-key.sha256 is that key's fingerprint: the same script and the same files, one pin replaced. (The
    # first run of 2026-12-26 handed the script the pin in an environment variable and the script compared against
    # the real pin and sent nothing, as it should.)
    machine.succeed("systemctl stop television-hook.timer")
    machine.succeed("systemctl start sshd")
    pinned = machine.succeed("cat ${standinHostKey}/fingerprint").strip()
    assert pinned.startswith("SHA256:"), pinned
    apply_standin = "${televisionStandin}/bin/television-apply"
    # The tools of a session, the set's: every BusyBox tool linked into /usr/bin that the hook legs have not linked
    # there (their links stay), as the set keeps them there.
    machine.succeed("for tool in $(busybox --list); do [ -e /usr/bin/$tool ] || ln -s \"$(command -v busybox)\" /usr/bin/$tool; done")
    # The hosts file of this system is a link into the store; the set's is a file its services write.
    machine.succeed("rm /etc/hosts && cp /etc/static/hosts /etc/hosts")
    # The client of the set's services, with what the Homebrew Channel does on the set with the call that blocks the
    # updates of LG: the preference the script reads and the lines of the hosts file. The install call stays as above.
    machine.succeed(
        "cat > /usr/bin/luna-send <<'STANDIN'\n#!/bin/sh\nprintf '%s\\n' \"$*\" >> " + luna_log + "\ncase \"$*\" in\n"
        "  *com.webos.appInstallService/dev/install*)\n"
        "    package=$(printf '%s' \"$*\" | sed -n 's/.*\"ipkUrl\":\"\([^\"]*\)\".*/\\1/p')\n"
        "    mkdir -p /media/developer/apps && cd /media/developer/apps && ${pkgs.binutils}/bin/ar p \"$package\" fake-data.tar.gz | tar xzf - ;;\n"
        "  *org.webosbrew.hbchannel*setConfiguration*blockUpdates*)\n"
        "    mkdir -p /var/luna/preferences && touch /var/luna/preferences/webosbrew_block_updates\n"
        "    printf '127.0.0.1 snu.lge.com\\n127.0.0.1 su.lge.com\\n' >> /etc/hosts ;;\nesac\nSTANDIN"
    )
    machine.succeed("chmod 755 /usr/bin/luna-send")
    # The ssh server of the set, as the hook starts it there (the name of the process and the -s of its command line are
    # what the hook reads), on a port of its own so that it does not take the one of this system's server, and in the
    # foreground: the server puts itself into the background unless told otherwise, and the unit ends with its first
    # process. The real server, not a script of that name: this system's pidof reads the executable behind a process,
    # the shell of a script, and found none (two runs of 2026-12-26).
    machine.succeed("systemd-run --quiet --unit=dropbear-standin \"$(command -v dropbear)\" -F -R -s -p 127.0.0.1:2222 -P /var/run/dropbear-standin.pid")
    machine.succeed("sleep 1")
    assert machine.succeed("pidof dropbear | wc -w").strip() == "1", machine.succeed("pidof dropbear; true")
    hook_file = hook_dir + "/50-systemnix"
    authorized = "/home/root/.ssh/authorized_keys"
    machine.succeed("mkdir -p /home/root/.ssh && chmod 700 /home/root/.ssh")
    # The first session enters with this key: the script writes the file itself only in the apply, after it has read the set.
    machine.succeed("cp " + key + ".pub " + authorized + " && chmod 600 " + authorized)
    # The version of the second browser the tree pins, as the script names it: a set that carries it is not asked to
    # install (the real package is the set's alone; legs 16 and 17 run that step against a package of their own). The
    # file of the package is a wrapper of four lines around the script; the script is the path it execs (the dots
    # stand for the quote and the dollar sign of the wrapper's line, which need no quoting here).
    wrapped = machine.succeed("sed -n 's/^exec .\\(.*\\).  ..@./\\1/p' " + apply_standin).strip()
    assert wrapped, "the wrapper of the apply script names no script: " + apply_standin
    pinned_version = machine.succeed("sed -n \"s/^browser_version='\\(.*\\)'$/\\1/p\" " + wrapped).strip()
    assert re.fullmatch(r"[0-9.]+", pinned_version), "the version read from the script: " + repr(pinned_version)
    machine.succeed("mkdir -p " + browser2)
    machine.succeed("printf '{\\\"id\\\": \\\"%s\\\", \\\"version\\\": \\\"%s\\\"}\\n' " + app_id + " " + pinned_version + " > " + browser2 + "/appinfo.json")

    def run_apply(mode, script=apply_standin):
        # The apply script of a build of the package (the stand-in's by default), as root on this host, traced and
        # bounded: its exit code and its words. The words are the script's own; the trace is joined to them when the
        # script does not end as a leg expects, and a hang reads as 124 with the last lines of the trace, which name
        # its step.
        status, text = machine.execute(
            "env SHELLOPTS=xtrace timeout 150 " + script + " " + mode + " --host 127.0.0.1 --identity " + key + " 2>&1"
        )
        words = "\n".join(line for line in text.splitlines() if not line.startswith("+")) + "\n"
        if status not in (0, 1):
            words += "\n--- trace, last lines:\n" + "\n".join(text.splitlines()[-60:]) + "\n"
        return status, words

    with subtest("20. the compare names what a stale stand-in lacks and writes nothing"):
        machine.succeed("echo stale > " + hook_file + " && echo stale > " + ca_file)
        # A key given by hand: the file holds one more than the tree names, and the session still enters with the first.
        machine.succeed("mkdir -p /var/lib/television-apply-test && ssh-keygen -q -t ed25519 -N \"\" -f /var/lib/television-apply-test/foreign")
        machine.succeed("cat /var/lib/television-apply-test/foreign.pub >> " + authorized)
        machine.succeed("rm -f /var/lib/webosbrew/systemnix-boot-stamp")
        status, words = run_apply("--check")
        assert status == 1, words
        for line in ("DIFF  hook", "DIFF  ca", "DIFF  keys"):
            assert line in words, line + " not named in: " + words
        assert machine.succeed("cat " + hook_file).strip() == "stale", "the compare wrote"
        assert machine.succeed("wc -l < " + authorized).strip() == "2", "the compare wrote the keys"

    with subtest("21. the apply puts the files of the tree on the stand-in, starts the hook as the boot does, and reads a set that carries what the tree carries"):
        status, words = run_apply("")
        assert status == 0, words
        assert "DIFF" not in words, words
        assert "carries what the tree carries (apply)" in words, words
        for line in (
            "ok    hook ran",
            "ok    updates",
            "ok    update_hosts",
            "ok    rules",
            "ok    keys",
            "ok    profile",
            "ok    browser ca",
            "ok    browser2 ca",
            "ok    insecure",
        ):
            assert line in words, line + " not in the words of the apply:\n" + words
        assert machine.succeed("sha256sum " + hook_file + " " + share + "/50-systemnix | cut -c1-64 | uniq | wc -l").strip() == "1"
        assert machine.succeed("cmp -s " + ca_file + " " + share + "/dnsblockd-ca.pem && echo same").strip() == "same"
        assert machine.succeed("cmp -s /home/root/.profile " + share + "/profile && echo same").strip() == "same", "the profile on the set is not the file of the tree"
        assert machine.succeed("cat " + authorized) == machine.succeed("cat " + key + ".pub")
        assert machine.succeed("iptables -S | grep -c '^-A SYSTEMNIX'").strip() == "6"
        assert machine.succeed("test -f /var/luna/preferences/webosbrew_block_updates && echo blocked").strip() == "blocked"
        # The apply started the hook once more, without start_hook: the count of the log check follows.
        starts[0] += 1
        assert_log_clean()

    with subtest("22. after an apply the compare is quiet and a second apply changes nothing"):
        status, words = run_apply("--check")
        assert status == 0, words
        kept = hook_file + " " + ca_file + " " + authorized + " " + flags_file + " /home/root/.profile"
        before = machine.succeed("sha256sum " + kept)
        status, words = run_apply("")
        assert status == 0 and "DIFF" not in words, words
        assert machine.succeed("sha256sum " + kept) == before, "a second apply wrote a file"
        # The second apply started the hook once more.
        starts[0] += 1
        assert_log_clean()

    with subtest("23. a set that is off is named as such, and nothing is written"):
        machine.succeed("systemctl stop sshd")
        before = machine.succeed("sha256sum " + kept)
        for mode in ("--check", ""):
            status, words = run_apply(mode)
            assert status == 1, words
            assert "television-apply: no SSH answer from 127.0.0.1" in words, words
        assert machine.succeed("sha256sum " + kept) == before, "a run against a set that is off wrote here"
        machine.succeed("systemctl start sshd")

    with subtest("24. an apply that fails halfway names the step and writes nothing past it, and one whose hook does not run is not read as done"):
        # The certificate cannot land: a directory lies where its file goes. A key given by hand is in the file of
        # the keys, which a complete apply trims.
        machine.succeed("rm " + ca_file + " && mkdir " + ca_file)
        machine.succeed("cat /var/lib/television-apply-test/foreign.pub >> " + authorized)
        status, words = run_apply("")
        assert status != 0, words
        assert "the set did not run this" in words and "dnsblockd-ca.pem" in words, words
        assert "applied to" not in words, words
        assert machine.succeed("cat " + hook_file) == machine.succeed("cat " + share + "/50-systemnix"), "the hook was written past the failure"
        assert machine.succeed("wc -l < " + authorized).strip() == "2", "the keys were trimmed past the failure"
        machine.succeed("rmdir " + ca_file)
        # The files land and the hook does not run: the runner of the set runs nothing.
        machine.succeed("mv /usr/bin/run-parts /usr/bin/run-parts.kept && printf '#!/bin/sh\\n' > /usr/bin/run-parts && chmod 755 /usr/bin/run-parts")
        status, words = run_apply("")
        machine.succeed("mv /usr/bin/run-parts.kept /usr/bin/run-parts")
        assert status == 1, words
        assert "DIFF  hook ran" in words and "the stamp did not move" in words, words
        assert "carries what the tree carries" not in words, words
        assert machine.succeed("wc -l < " + authorized).strip() == "1", "the key given by hand stayed"
        # The next complete apply is read as done again.
        status, words = run_apply("")
        assert status == 0 and "DIFF" not in words, words
        starts[0] += 1
        assert_log_clean()

    arch = machine.succeed("uname -m").strip()
    hwid_file = "/var/lib/webosbrew/systemnix/hwid"
    fake = "${fakeHwid}/bin/hwid"
    not_run = "not run: the set is " + arch

    with subtest("25. the apply carries the hwid the tree carries to the set and reads it back by its hash; on a stand-in that is no ARM machine the tool is not run"):
        apply_with_hwid = "${televisionStandinHwid}/bin/television-apply"
        # A set without the file: the compare names it missing and prints no line about running it.
        status, words = run_apply("--check", apply_with_hwid)
        assert status == 1 and "DIFF  hwid" in words and not_run not in words, words
        assert machine.succeed("test -e " + hwid_file + " && echo present || echo absent").strip() == "absent", "the compare wrote the hwid"
        machine.succeed("echo stale > " + hwid_file)
        status, words = run_apply("--check", apply_with_hwid)
        assert status == 1 and "DIFF  hwid" in words, words
        assert machine.succeed("cat " + hwid_file).strip() == "stale", "the compare wrote the hwid"
        status, words = run_apply("", apply_with_hwid)
        assert status == 0 and "DIFF" not in words, words
        assert "ok    hwid" in words, words
        assert "ok    hwid_path" in words, words
        assert machine.succeed("readlink /home/root/.local/bin/hwid").strip() == "/var/lib/webosbrew/systemnix/hwid", "the hwid is not linked into the set's PATH"
        assert machine.succeed("sha256sum " + hwid_file + " " + fake + " | cut -c1-64 | uniq | wc -l").strip() == "1", "the hwid on the set is not the file of the tree"
        assert machine.succeed("test -x " + hwid_file + " && echo executable").strip() == "executable", "the hwid on the set is not executable"
        assert not_run in words, words
        starts[0] += 1
        assert_log_clean()
        # A second apply changes nothing for that file, and the compare is quiet.
        before = machine.succeed("sha256sum " + hwid_file)
        status, words = run_apply("--check", apply_with_hwid)
        assert status == 0 and "DIFF" not in words, words
        assert machine.succeed("sha256sum " + hwid_file) == before

    with subtest("26. a set that carries a hwid the tree does not is named as a note, and the apply of a tree that carries none leaves the file"):
        # The build without hwid against the set that now carries one: nothing to compare, so no difference and no exit 1.
        status, words = run_apply("--check")
        assert status == 0, words
        assert "note  hwid" in words and "the tree carries none" in words and "DIFF" not in words, words
        status, words = run_apply("")
        assert status == 0 and "DIFF" not in words, words
        assert machine.succeed("test -x " + hwid_file + " && echo kept").strip() == "kept", "the apply removed the hwid the tree does not carry"
        assert machine.succeed("test -L /home/root/.local/bin/hwid && echo kept").strip() == "kept", "the apply removed the hwid link"
        assert not_run in words, words
        starts[0] += 1
        assert_log_clean()

    btop_file = "/var/lib/webosbrew/systemnix/btop"
    btop_launcher = "/home/root/.local/bin/btop"
    fake_btop = "${fakeBtop}/bin/btop"
    btop_launcher_source = "${televisionStandinBtop}/share/television/btop-run"

    with subtest("27. the apply carries btop and its launcher to the set and reads them back by their hashes; on a stand-in that is no ARM machine the tool is not run"):
        apply_with_btop = "${televisionStandinBtop}/bin/television-apply"
        status, words = run_apply("--check", apply_with_btop)
        assert status == 1 and "DIFF  btop" in words and "DIFF  btop_run" in words, words
        assert machine.succeed("test -e " + btop_file + " && echo present || echo absent").strip() == "absent", "the compare wrote btop"
        assert machine.succeed("test -e " + btop_launcher + " && echo present || echo absent").strip() == "absent", "the compare wrote the launcher"
        machine.succeed("echo stale > " + btop_file)
        status, words = run_apply("--check", apply_with_btop)
        assert status == 1 and "DIFF  btop" in words, words
        assert machine.succeed("cat " + btop_file).strip() == "stale", "the compare wrote btop"
        status, words = run_apply("", apply_with_btop)
        assert status == 0 and "DIFF" not in words, words
        assert "ok    btop" in words and "ok    btop_run" in words, words
        assert machine.succeed("sha256sum " + btop_file + " " + fake_btop + " | cut -c1-64 | uniq | wc -l").strip() == "1", "the btop on the set is not the file of the tree"
        assert machine.succeed("test -x " + btop_file + " && echo executable").strip() == "executable", "the btop on the set is not executable"
        assert machine.succeed("sha256sum " + btop_launcher + " " + btop_launcher_source + " | cut -c1-64 | uniq | wc -l").strip() == "1", "the launcher on the set is not the file of the tree"
        assert machine.succeed("test -x " + btop_launcher + " && echo executable").strip() == "executable", "the launcher on the set is not executable"
        assert not_run in words, words
        starts[0] += 1
        assert_log_clean()
        # A second apply changes nothing for those files, and the compare is quiet.
        before = machine.succeed("sha256sum " + btop_file + " " + btop_launcher)
        status, words = run_apply("--check", apply_with_btop)
        assert status == 0 and "DIFF" not in words, words
        status, words = run_apply("", apply_with_btop)
        assert status == 0 and "DIFF" not in words, words
        assert machine.succeed("sha256sum " + btop_file + " " + btop_launcher) == before
        starts[0] += 1
        assert_log_clean()

    with subtest("28. a set that carries a btop the tree does not is named as a note, and the apply of a tree that carries none leaves the files"):
        status, words = run_apply("--check")
        assert status == 0, words
        assert "note  btop" in words and "the tree carries none" in words and "DIFF" not in words, words
        status, words = run_apply("")
        assert status == 0 and "DIFF" not in words, words
        assert machine.succeed("test -x " + btop_file + " && test -x " + btop_launcher + " && echo kept").strip() == "kept", "the apply removed the btop the tree does not carry"
        assert not_run in words, words
        starts[0] += 1
        assert_log_clean()
  '';
}
