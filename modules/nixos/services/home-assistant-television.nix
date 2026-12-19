# Runbook: docs/services/lg-tv.md
#
# The television in Home Assistant, paired without a prompt.
#
# Home Assistant's LG webOS integration makes a config entry through a flow
# that shows a prompt on the television's screen; the key the television
# hands out then lives in the config entry. That needs a person with the
# remote, every time the instance is built again.
#
# This module does the same through the root access SystemNix has to the
# television (pkgs/television): before every start of Home Assistant, one
# step makes a client key, writes the pairing record straight into the
# television's own pairing store over SSH (as the service that owns that
# store), and seeds the config entry into Home Assistant's config-entry
# store. A television that does not answer holds nothing up: Home Assistant
# starts without the entry, and a timer pairs it later and restarts Home
# Assistant once to load it.
#
#   services.home-assistant.television.enable   on evo-x2, next to services.home-assistant.enable
#   key and receipt                             <configDir>/television/{client_key,registered_key}
#   the pairing record on the television        kind com.webos.secondscreen.gateway.clientprofile:1
_: {
  flake.nixosModules.home-assistant-television =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (import ../../../lib/default.nix lib)
        harden
        ioTier
        onFailure
        serviceOneshotDefaults
        ;

      cfg = config.services.home-assistant.television;
      dnsLocal = import ../../../platforms/common/dns-local.nix;
      # The fingerprint of the television's SSH host key, the same file the
      # apply script of pkgs/television proves it against.
      hostKeyFingerprint = lib.trim (lib.fileContents ../../../pkgs/television/host-key.sha256);
      stateDir = "${config.services.home-assistant.configDir}/television";
      unit = "home-assistant-television-pair";

      # One step for two callers: the Home Assistant unit before every start
      # (outside its sandbox, as root: it reads lars's SSH key) and the pair
      # timer. Everything the step needs is an argument; nothing is read from
      # the environment.
      pairStep =
        around:
        [
          "${pkgs.python3}/bin/python"
          "${televisionScript}"
          config.services.home-assistant.configDir
          "--host"
          cfg.host
          "--identity"
          cfg.sshIdentity
          "--fingerprint"
          hostKeyFingerprint
          "--title"
          cfg.name
          "--permissions"
          (lib.concatStringsSep "," cfg.permissions)
          "--ssh"
          "${pkgs.openssh}/bin/ssh"
          "--keyscan"
          "${pkgs.openssh}/bin/ssh-keyscan"
          "--keygen"
          "${pkgs.openssh}/bin/ssh-keygen"
        ]
        ++ lib.optionals around [
          "--around-service"
          "home-assistant.service"
        ];

      televisionScript = pkgs.writeText "home-assistant-television.py" ''
        """Pair the television with Home Assistant without a prompt, and seed its config entry.

        Usage: python home-assistant-television.py <config dir> --host <address> --identity <key file>
                 --fingerprint <SHA256:...> --title <name> --permissions <A,B,C>
                 --ssh <path> --keyscan <path> --keygen <path> [--around-service <unit>]

        The step keeps one client key under <config dir>/television. While the
        television has no pairing record for that key, the step proves the
        television's host key, writes the record into its pairing store over
        SSH (as the service that owns the store) and keeps a receipt. With the
        receipt in place it puts the config entry into Home Assistant's
        config-entry store: added once, and carrying the key from then on. A
        television that does not answer changes nothing there.
        """

        import argparse
        import json
        import os
        import secrets
        import shlex
        import subprocess
        import sys
        import tempfile
        import time
        from datetime import datetime, timezone
        from pathlib import Path

        KIND = "com.webos.secondscreen.gateway.clientprofile:1"
        CALLER = "com.webos.service.secondscreen.gateway"
        STORE_KEY = "core.config_entries"
        DOMAIN = "webostv"
        ALPHABET = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"


        def note(message):
            print(f"home-assistant-television: {message}", flush=True)


        class TelevisionUnavailable(Exception):
            """The television does not answer, or it is not the one the tree names."""


        def ulid():
            """A config entry id in the form Home Assistant makes them: 48 bits of time, 80 of chance."""
            value = (int(time.time() * 1000) << 80) | secrets.randbits(80)
            return "".join(ALPHABET[(value >> (5 * (25 - index))) & 31] for index in range(26))


        def run(command, timeout):
            try:
                return subprocess.run(command, capture_output=True, text=True, timeout=timeout)
            except subprocess.TimeoutExpired as error:
                raise TelevisionUnavailable(
                    f"{' '.join(command[:3])} gave no answer in {timeout} s"
                ) from error
            except OSError as error:
                raise TelevisionUnavailable(f"{command[0]}: {error}") from error


        def write_private(path, text, owner):
            temporary = path.with_name(path.name + ".tmp")
            temporary.write_text(text)
            os.chmod(temporary, 0o600)
            os.chown(temporary, owner.st_uid, owner.st_gid)
            temporary.replace(path)


        def answer_of(text, host):
            """The answer of luna-send inside what ssh printed: the last JSON object that is one.

            luna-send prints its answer after any banner of the connection, so
            the objects are read from the end.
            """
            decoder = json.JSONDecoder()
            for position in [index for index, character in enumerate(text) if character == "{"][::-1]:
                try:
                    document, _ = decoder.raw_decode(text[position:])
                except ValueError:
                    continue
                if isinstance(document, dict) and "returnValue" in document:
                    return document
            raise TelevisionUnavailable(
                f"the television's luna-send printed no answer ({text.strip()[:120]!r})"
            )


        class Television:
            """One luna call per method, each after the television proved its host key."""

            def __init__(self, options):
                self.options = options

            def luna(self, uri, payload):
                # luna-send prints its answer only on a terminal, so the call runs under a forced pty.
                remote = shlex.join(
                    ["luna-send", "-i", "-n", "1", "-a", CALLER, uri, json.dumps(payload)]
                )
                answer = run(self.ssh + [remote], 15)
                return answer_of((answer.stdout + answer.stderr).replace("\r", ""), self.options.host)

            def profiles(self):
                answer = self.luna("luna://com.palm.db/find", {"query": {"from": KIND}})
                if not answer.get("returnValue"):
                    raise TelevisionUnavailable(
                        "the television did not read its pairing store ("
                        + str(answer.get("errorText", answer.get("errorCode")))
                        + ")"
                    )
                return answer.get("results", [])

            def knows(self, key):
                return any(profile.get("clientKey") == key for profile in self.profiles())

            def add(self, profile):
                answer = self.luna("luna://com.palm.db/put", {"objects": [profile]})
                if not answer.get("returnValue"):
                    raise TelevisionUnavailable(
                        "the television refused the pairing record ("
                        + str(answer.get("errorText", answer.get("errorCode")))
                        + ")"
                    )
                if not self.knows(profile["clientKey"]):
                    raise TelevisionUnavailable("the pairing record did not land in the store")

            def connect(self):
                """Prove the television's host key, then open the SSH command line."""
                scan = run(
                    [self.options.keyscan, "-T", "5", "-t", "ed25519", self.options.host], 9
                )
                lines = [line for line in scan.stdout.splitlines() if line.strip()]
                if scan.returncode != 0 or not lines:
                    raise TelevisionUnavailable(f"no SSH answer from {self.options.host}")
                self.scratch = tempfile.TemporaryDirectory()
                known_hosts = Path(self.scratch.name, "known_hosts")
                known_hosts.write_text("\n".join(lines) + "\n")
                shown = run(
                    [self.options.keygen, "-lf", str(known_hosts), "-E", "sha256"], 5
                ).stdout.split()[1]
                if shown != self.options.fingerprint:
                    raise TelevisionUnavailable(
                        f"{self.options.host} presents host key {shown}, the tree says "
                        f"{self.options.fingerprint}"
                    )
                self.ssh = [
                    self.options.ssh,
                    "-tt",
                    "-i",
                    self.options.identity,
                    "-o",
                    f"UserKnownHostsFile={known_hosts}",
                    "-o",
                    "StrictHostKeyChecking=yes",
                    "-o",
                    "BatchMode=yes",
                    "-o",
                    "ConnectTimeout=8",
                    "-o",
                    "LogLevel=ERROR",
                    f"root@{self.options.host}",
                ]

            def close(self):
                if getattr(self, "scratch", None) is not None:
                    self.scratch.cleanup()


        def read_store(store):
            """Home Assistant's config-entry store, or the empty one; anything else is an error."""
            if not store.exists():
                return {"version": 1, "minor_version": 5, "key": STORE_KEY, "data": {"entries": []}}
            try:
                document = json.loads(store.read_text())
                assert document["key"] == STORE_KEY
                assert isinstance(document["data"]["entries"], list)
            except (ValueError, KeyError, TypeError, AssertionError) as error:
                print(
                    f"home-assistant-television: {store} is not a config-entry store Home Assistant "
                    f"can read ({error!r}); nothing was changed",
                    file=sys.stderr,
                )
                return None
            return document


        def seed(document, host, key, title):
            """The config entry, added once and carrying the key; what changed, or nothing."""
            entries = document["data"]["entries"]
            mine = [
                entry
                for entry in entries
                if entry.get("domain") == DOMAIN and (entry.get("data") or {}).get("host") == host
            ]
            now = datetime.now(timezone.utc).isoformat()
            if not mine:
                entries.append(
                    {
                        "created_at": now,
                        "data": {"host": host, "client_secret": key},
                        "disabled_by": None,
                        "discovery_keys": {},
                        "domain": DOMAIN,
                        "entry_id": ulid(),
                        "minor_version": 1,
                        "modified_at": now,
                        "options": {},
                        "pref_disable_new_entities": False,
                        "pref_disable_polling": False,
                        "source": "user",
                        "subentries": [],
                        "title": title,
                        "unique_id": None,
                        "version": 1,
                    }
                )
                return "the config entry was added"
            changed = ""
            for entry in mine:
                if entry["data"].get("client_secret") != key:
                    entry["data"]["client_secret"] = key
                    entry["modified_at"] = now
                    changed = "the config entry now carries the television's key"
            return changed


        def main(argv):
            parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
            parser.add_argument("config_dir")
            parser.add_argument("--host", required=True)
            parser.add_argument("--identity", required=True)
            parser.add_argument("--fingerprint", required=True)
            parser.add_argument("--title", required=True)
            parser.add_argument("--permissions", help="comma separated, the names of the television's pairing store")
            parser.add_argument("--ssh", required=True)
            parser.add_argument("--keyscan", required=True)
            parser.add_argument("--keygen", required=True)
            parser.add_argument("--around-service")
            options = parser.parse_args(argv[1:])

            config_dir = Path(options.config_dir)
            config_dir.mkdir(mode=0o700, parents=True, exist_ok=True)
            # Everything the step writes belongs to the account Home Assistant runs as:
            # the owner of its directory.
            owner = config_dir.stat()
            state = config_dir / "television"
            state.mkdir(mode=0o700, exist_ok=True)
            os.chown(state, owner.st_uid, owner.st_gid)
            key_file = state / "client_key"
            receipt = state / "registered_key"
            key = key_file.read_text().strip() if key_file.exists() else ""
            if not key:
                key = secrets.token_hex(16)
                write_private(key_file, key + "\n", owner)
                note("a client key was made for the television")

            if not receipt.exists() or receipt.read_text().strip() != key:
                television = Television(options)
                try:
                    television.connect()
                    if television.knows(key):
                        note("the television knows this key already")
                    else:
                        television.add(
                            {
                                "_kind": KIND,
                                "clientKey": key,
                                "hashSeed": secrets.token_hex(16),
                                "signed": {},
                                "unsigned": {
                                    "appId": "io.homeassistant",
                                    "localizedAppNames": {"": "Home Assistant"},
                                    "localizedVendorNames": {"": "SystemNix"},
                                    "permissions": options.permissions.split(","),
                                    "vendorId": "systemnix",
                                },
                            }
                        )
                        note("the pairing record was written into the television's store")
                except TelevisionUnavailable as error:
                    note(
                        f"{error}; the television is not paired now, Home Assistant goes without it "
                        "and the next run tries again"
                    )
                    return 0
                finally:
                    television.close()
                write_private(receipt, key + "\n", owner)

            store = config_dir / ".storage" / STORE_KEY
            document = read_store(store)
            if document is None:
                return 1
            changed = seed(document, options.host, key, options.title)
            if not changed:
                return 0
            if options.around_service:
                # Home Assistant keeps the store in memory while it runs: it is stopped
                # for the write and started after it.
                run(["systemctl", "stop", options.around_service], 180)
            store.parent.mkdir(parents=True, exist_ok=True)
            write_private(store, json.dumps(document, indent=2) + "\n", owner)
            note(changed)
            if options.around_service:
                run(["systemctl", "start", options.around_service], 180)
                note(f"{options.around_service} was stopped and started to load it")
            return 0


        if __name__ == "__main__":
            sys.exit(main(sys.argv))
      '';
    in
    {
      options.services.home-assistant.television = {
        enable = lib.mkEnableOption ''
          the television (the rooted webOS machine at hostRecords.television) as a
          media player, a switch and a notify target in Home Assistant, through
          its LG webOS integration: paired without a prompt, by writing the
          pairing record into the television's own store over SSH and seeding
          the config entry before every start
        '';

        host = lib.mkOption {
          type = lib.types.nonEmptyStr;
          default = dnsLocal.hostRecords.television;
          description = "The television's address (hostRecords.television by default).";
        };

        name = lib.mkOption {
          type = lib.types.nonEmptyStr;
          default = "Television";
          description = "The config entry's title, and so the media player's friendly name.";
        };

        permissions = lib.mkOption {
          type = lib.types.listOf (lib.types.strMatching "[A-Z_]+");
          # What a paired remote control application holds on this television
          # (the two profiles of LG's own applications, read on 2026-12-19):
          # every group the integration calls belongs to it.
          default = [
            "LAUNCH"
            "LAUNCH_WEBAPP"
            "APP_TO_APP"
            "CONTROL_AUDIO"
            "CONTROL_POWER"
            "CONTROL_DISPLAY"
            "CONTROL_INPUT_JOYSTICK"
            "CONTROL_INPUT_MEDIA_PLAYBACK"
            "CONTROL_INPUT_MEDIA_RECORDING"
            "CONTROL_INPUT_TV"
            "CONTROL_INPUT_TEXT"
            "CONTROL_MOUSE_AND_KEYBOARD"
            "READ_INSTALLED_APPS"
            "READ_RUNNING_APPS"
            "READ_CURRENT_CHANNEL"
            "READ_INPUT_DEVICE_LIST"
            "READ_NETWORK_STATE"
            "READ_SETTINGS"
            "READ_STORAGE_DEVICE_LIST"
            "READ_TV_CHANNEL_LIST"
            "READ_TV_PROGRAM_INFO"
            "READ_UPDATE_INFO"
            "WRITE_NOTIFICATION_TOAST"
            "WRITE_SETTINGS"
            "CHECK_BLUETOOTH_DEVICE"
            "CONTROL_USER_INFO"
            "CONTROL_TIMER_INFO"
          ];
          description = ''
            The permissions of Home Assistant's pairing record on the
            television, the names of the television's pairing store.
          '';
        };

        sshIdentity = lib.mkOption {
          type = lib.types.nonEmptyStr;
          default = "/home/lars/.ssh/id_ed25519";
          description = ''
            The private SSH key of evo-x2 that the television's key file names
            (pkgs/television puts its public half there). The step runs as root
            and reads it through the pairing step outside Home Assistant's
            sandbox.
          '';
        };

        pairInterval = lib.mkOption {
          type = lib.types.strMatching "[0-9]+(s|min|h)";
          default = "10min";
          description = ''
            How often the pair timer looks: a television that was off while
            Home Assistant started is paired at the next look.
          '';
        };
      };

      options.services.home-assistant.televisionScript = lib.mkOption {
        type = lib.types.package;
        internal = true;
        readOnly = true;
        default = televisionScript;
        description = ''
          The script that pairs the television and seeds its config entry.
          Internal: the selftest in flake/parts/checks/selftests.nix runs it
          directly.
        '';
      };

      config = lib.mkIf (config.services.home-assistant.enable && cfg.enable) {
        services.home-assistant.extraComponents = [ "webostv" ];

        # Outside Home Assistant's sandbox and as root: the step reads lars's
        # SSH key and writes the config-entry store before the service reads it.
        systemd.services.home-assistant.serviceConfig.ExecStartPre = [
          "+${lib.concatStringsSep " " (pairStep false)}"
        ];

        systemd.services.${unit} = {
          inherit onFailure;
          description = "Pair the television with Home Assistant (a television that was off gets another chance)";
          after = [ "network-online.target" ];
          wants = [ "network-online.target" ];
          serviceConfig = lib.mkMerge [
            {
              # Merged outside harden{}: its guard refuses lifecycle keys inside a fragment.
              Type = "oneshot";
              ExecStart = lib.concatStringsSep " " (pairStep true);
            }
            (harden {
              # Root reads lars's key under /home and hands its files to Home
              # Assistant's user inside that user's directory: chown needs
              # CAP_CHOWN, a write there CAP_DAC_OVERRIDE, the mode bits of a
              # file root does not own CAP_FOWNER. The search capability alone
              # failed every run of this unit at the chown with EPERM (16 runs,
              # 2026-12-19 09:14 to 11:44, generation 1071), and no build
              # sandbox sees a dropped capability: only the live unit does.
              ProtectHome = lib.mkForce "read-only";
              CapabilityBoundingSet = lib.mkForce [
                "CAP_CHOWN"
                "CAP_DAC_OVERRIDE"
                "CAP_DAC_READ_SEARCH"
                "CAP_FOWNER"
              ];
              MemoryMax = "256M";
            })
            (serviceOneshotDefaults { })
            ioTier.background
          ];
        };

        systemd.timers.${unit} = {
          description = "Look whether the television needs pairing with Home Assistant";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnBootSec = "3min";
            OnUnitActiveSec = cfg.pairInterval;
            AccuracySec = "1min";
          };
        };
      };
    };
}
