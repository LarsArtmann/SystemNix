# Runbook: docs/services/home-assistant.md
# home-assistant — Home Assistant on the nixpkgs module (upstream's
# "Core" install form, unsupported by the Home Assistant project since
# 2025.12), adopted 2026-12-11 for one job: meter the display behind a
# Shelly Plug M Gen3 and turn its kWh into PLN. Since 2026-12-14 it also
# shows what the displays on the host are doing and how long they are on,
# and since 2026-12-16 it reads what sensors broadcast over Bluetooth in
# Xiaomi's format (the temperature and humidity monitor).
#
# Wraps the nixpkgs module (services.home-assistant) with SystemNix wiring:
#   - configuration.yaml rendered from Nix (services.home-assistant.config):
#     loopback HTTP behind the registry vHost, the shelly, energy and
#     xiaomi_ble components, one price helper and the "metered plug" sensors.
#   - The display sensors (services.home-assistant.displays): the state of
#     the monitor and the TV, what the monitor reports over DDC/CI (read
#     from the display-telemetry sampler's file, services.display-telemetry),
#     and the hours each display and the load behind the metered plug were on.
#   - A build-time gate: the rendered configuration.yaml must pass Home
#     Assistant's own config check at the version being deployed. The gate
#     also proves that every service a script action names, when the name is
#     not a template, is one the deployed package has or a script the
#     configuration declares (2026-12-16: a typo in an action name passed
#     the config check, which validates the shape of an action only), and
#     that every feature type a dashboard card names is one the deployed
#     frontend has (the config check reads no dashboard).
#   - Loopback only; Caddy (hass.<domain>, plain vHost) is the only way in.
#     Users sign in through Pocket ID. Home Assistant 2026.12 has no OpenID
#     sign-in of its own and takes none from a custom integration, so the
#     auth_oidc custom component (hass-oidc-auth, nixpkgs) takes over the
#     login page: it runs the Pocket ID sign-in and then finishes Home
#     Assistant's own login flow for the account the Pocket ID user is
#     linked to (the owner's). The owner's password stays as the break-glass
#     login.
#
# Facts measured before this module landed (2026-12-11, Home Assistant
# 2026.11.3 from the locked nixpkgs, scratch boots on evo-x2; the gate facts
# were re-measured on 2026.12.1 on 2026-12-12; the narrative is in
# docs/services/home-assistant.md "Measured"):
#
#   - `hass --script check_config` cannot run from the nixpkgs package: it
#     insists on installing colorlog at one exact upstream pin through
#     pip/uv before it starts. The gate calls the same check function.
#   - That check reports a rejected component config three ways: collected
#     errors (result["except"]), collected warnings keyed by the component
#     (result["warn"]), and "Invalid config for ..." lines it only logs (the
#     template schema does that). A gate that reads result["except"] alone is
#     green on a typo that switches every metered plug sensor off (proven
#     2026-12-11: an unknown key in a template sensor left the old gate at
#     exit 0). The gate fails on all three.
#   - nixpkgs ships some component packages at another version than Home
#     Assistant's pin (2026-12-11: openai 3.14.1 against the 3.26.0 pin,
#     dbus-fast, zeroconf, pymicro-vad, file-read-backwards, PyTurboJPEG).
#     The check then refuses to process a component with such a pin and
#     whoever depends on it, and says so in one warning. Tolerating that
#     warning left the gate blind: on 2026.12.1 it validated neither
#     utility_meter (cronsim 2.9 against the 2.8 pin) nor default_config, and
#     a utility_meter cycle that does not exist passed the build (proven
#     2026-12-12). The gate now answers the pin check with "met" when the
#     deployed package carries the package at any version, which is what the
#     unit does at start (--skip-pip), and fails when the check did not
#     validate a component the YAML names. It installs nothing: Home
#     Assistant's installer is a stub, and a package that is missing
#     altogether still fails.
#   - /api/discovery_info answers 404 on this version. The unauthenticated
#     probes that work are / (frontend HTML) and /auth/providers.
#   - The unit runs with --skip-pip (the nixpkgs wrapper), so Home Assistant
#     checks no integration requirement pin at runtime.
#   - Jinja binds `| filter` tighter than `*`: a cost template needs the
#     whole product in parentheses before `| round(2)` (the first scratch
#     render returned 0.43992 where 0.44 was meant).
#   - The Energy cost dashboard (/energy-cost) is a YAML-mode dashboard
#     rendered from Nix and linked into the state directory at every
#     start, so it follows the generations and a rebuilt instance gets it
#     back without a UI step. An assertion keeps it to the entities this
#     module defines, and the gate keeps its feature types to those the
#     deployed frontend has (2026-12-16: a "text-input" feature on the
#     "Text to say" tile was a red "Configuration error" chip with every
#     gate green; home-assistant-frontend 20261125.5 has no text feature,
#     and the detail dialog the tile opens on tap is where the value is
#     edited).
#   - The Airspace dashboard (/airspace-3d) is the same kind of file with the
#     Airspace 3D card over the sensor of the Flightradar24 integration
#     (services.home-assistant.airspace, 2026-12-21). Dashboard resources
#     stay in storage mode, Home Assistant's default: the unit merges the
#     card into .storage/lovelace_resources before every start, keyed by
#     the path of its URL. YAML resource mode would turn off the two other
#     writers of that store, the Flightradar24 integration (it registers
#     its own three cards there) and the Marketplace. /local is served
#     with a month of cache, so the query of the URL is the store hash of
#     the card's package and changes with the file. The config check reads
#     no dashboard and loads no custom component the YAML does not name,
#     so the gate loads flightradar24 the way the integration's config
#     flow will and proves that every `custom:` card type a dashboard
#     names is defined in the resource file Nix registers. The config
#     entry of the integration is the owner's step in the interface.
#   - The Overview (/home/overview, the page the instance opens on) is
#     Home Assistant's own generated home panel: it takes neither YAML nor
#     a dashboard config. Since 2026-12-17 the unit merges the tiles,
#     shortcuts and labels Nix declares into the two stores the frontend
#     reads before every start, and seeds Home Assistant's own Energy
#     dashboard at the first start (services.home-assistant.overview and
#     services.home-assistant.energyDashboard).
#   - The television is woken by a script (script.turn_on_television, a
#     tile of the Overview and a button of the Energy cost dashboard): magic
#     packets to the set's Wi-Fi address, then (since 2026-12-25) the
#     dashboard of the set opened in its second browser through the set's
#     media player. It needs "Turn On Via WiFi" on in
#     the set's own network settings, and with that switch on the set's
#     connector stays connected in standby, so the TV state reads the set's
#     media player beside the kernel's view (services.home-assistant.displays).
#   - The first-run dialog of a fresh instance ends with a step that sets
#     up four integrations (met, radio_browser, shopping_list,
#     google_translate). Three of them fail on this build (2026-12-13:
#     the packages metno, radios and gtts are not in it), so a headless
#     onboarding finishes that step through the API and deletes what it
#     created (docs/services/home-assistant.md).
#   - An anonymous /api/ call is no probe: the http component's ban
#     middleware logs every 401 as "Login attempt or request with invalid
#     authentication" and raises a "Login attempt failed" notification in
#     the UI (2026.12.1). The Gatus check reads /auth/providers instead, a
#     view that needs no token (400 until the owner account exists, 200
#     after).
#   - The HTTP settings do not go into YAML. Since 2026.12 Home Assistant
#     keeps them in /var/lib/hass/.storage/http and stages an http: block
#     from YAML as a trial: five minutes after the first start, unless a
#     signed-in admin confirms it, the server restarts onto the built-in
#     default (every interface, port 8123) and never applies the YAML
#     again. The unit seeds the store from Nix at its first start instead.
#   - With the shelly component loaded the upstream module grants
#     CAP_NET_ADMIN + CAP_NET_RAW (it files shelly under its Bluetooth
#     users) and switches hardware.bluetooth on.
#
# Facts measured on 2026-12-13 (Home Assistant 2026.12.1, the real plug
# against a scratch instance on evo-x2 in the unit's module path):
#
#   - A template on integration_entities() never follows an integration
#     added in the UI. Home Assistant re-renders a template when an entity
#     the last render referenced changes, and that function references
#     nothing: the first metered plug sensor rendered against an empty
#     entity list and read 0.0 W for as long as the instance ran. A template
#     that iterates states.sensor tracks the domain; it followed the plug
#     2 s after the add, without a restart. The gate refuses the function in
#     configuration.yaml.
#   - A numeric template sensor renders an unknown state as None ({{ none }}).
#     The word "unknown" passes the template and fails the sensor's numeric
#     check, logged as "Received invalid sensor state" at every render.
#   - The component packages reach the process through the unit's PYTHONPATH
#     (the upstream module sets environment.PYTHONPATH from the package),
#     not through the hass launcher's site directories: an import test
#     started through the launcher alone reports every component dependency
#     missing. The gate runs in the unit's PYTHONPATH and loads every
#     integration listed in extraComponents the way a config flow does,
#     because the owner adds those in the UI and the YAML never names them.
#   - A Shelly switch exposes three entities with the energy device class
#     (consumed, returned, and a disabled second "consumed" one), so a sum
#     over the class doubles when the third is enabled.
#   - services.home-assistant.extraComponents is typed as an enum of the
#     package's components upstream: a name the package does not know is an
#     eval error at the option, so the gate needs no rule for that.
_: {
  flake.nixosModules.home-assistant =
    {
      config,
      lib,
      options,
      pkgs,
      ...
    }:
    let
      cfg = config.services.home-assistant;
      # What the tree knows of the television besides its address (platforms/common/television-facts.nix).
      televisionFacts = import ../../../platforms/common/television-facts.nix;
      inherit (config.networking) domain;
      lanIP = config.networking.local.lanIP;
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        onFailure
        ioTier
        ports
        ;
      port = ports.home-assistant;
      url = "https://hass.${domain}";

      # Grimmory's Home Assistant integration (github:Martreides/ha-grimmory)
      # is installed while the Grimmory service is on. The option is read
      # only where it exists: tests and minimal hosts import this module
      # alone, and a host without services.grimmory gets no integration.
      grimmoryEnabled = options ? services.grimmory && (config.services.grimmory.enable or false);
      grimmoryUrl = "http://127.0.0.1:${toString ports.grimmory}";
      grimmoryAdminPasswordPath = lib.attrByPath [
        "sops"
        "secrets"
        "grimmory_admin_password"
        "path"
      ] null config;
      grimmoryEntryEnabled = grimmoryEnabled && grimmoryAdminPasswordPath != null;
      grimmoryAdminUsername = "lars";
      grimmoryEntryTitle = "Grimmory";
      # Seed the Grimmory integration's config entry into Home Assistant's
      # config-entry store, before Home Assistant reads it. The integration
      # has no YAML configuration and its config flow sends an OIDC user
      # through Pocket ID; the local admin account of the sops secret is the
      # one credential the deployment can use without a person at the
      # browser. Existing entries are left alone (Home Assistant rotates
      # their refresh tokens); a Grimmory that does not answer leaves the
      # store untouched so Home Assistant still starts.
      grimmoryEntryScript = pkgs.writeText "home-assistant-grimmory-entry.py" ''
        """Seed the Grimmory integration's config entry into Home Assistant's store.

        Usage: python home-assistant-grimmory-entry.py <config dir> --host <url>
                 --username <name> --password-file <file> --title <name> [--wait <seconds>]

        Reads Home Assistant's config-entry store, and when no grimmory entry
        exists yet, logs in to Grimmory's API with the local admin account
        (the sops secret) and adds the entry the integration's config flow
        would create: host, username, access and refresh token, all libraries
        (library_id null) and Grimmory as the progress source, version 2.
        An existing entry is left untouched; a Grimmory that does not answer
        leaves the store untouched and exits 0 so Home Assistant starts
        without it. A store Home Assistant cannot read fails the step (exit 1)
        and changes nothing. Nothing prints the password or a token.
        """

        import argparse
        import json
        import os
        import secrets
        import sys
        import time
        import urllib.error
        import urllib.request
        from datetime import datetime, timezone
        from pathlib import Path

        STORE_KEY = "core.config_entries"
        DOMAIN = "grimmory"
        ALPHABET = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"


        def note(message):
            print(f"home-assistant-grimmory: {message}", flush=True)


        def ulid():
            """A config entry id in Home Assistant's ULID form."""
            value = (int(time.time() * 1000) << 80) | secrets.randbits(80)
            return "".join(ALPHABET[(value >> (5 * (25 - index))) & 31] for index in range(26))


        def read_store(store):
            if not store.exists():
                return {"version": 1, "minor_version": 5, "key": STORE_KEY, "data": {"entries": []}}
            try:
                document = json.loads(store.read_text())
                assert document["key"] == STORE_KEY
                assert isinstance(document["data"]["entries"], list)
            except (ValueError, KeyError, TypeError, AssertionError) as error:
                print(
                    f"home-assistant-grimmory: {store} is not a config-entry store Home Assistant can read ({error!r}); nothing was changed",
                    file=sys.stderr,
                )
                return None
            return document


        def find_entry(document, host):
            for entry in document["data"]["entries"]:
                if entry.get("domain") != DOMAIN:
                    continue
                if entry.get("unique_id") == host or (entry.get("data") or {}).get("host") == host:
                    return entry
            return None


        def login(host, username, password, wait):
            url = host.rstrip("/") + "/api/v1/auth/login"
            payload = json.dumps({"username": username, "password": password}).encode()
            deadline = time.monotonic() + max(0.0, wait)
            last = None
            while True:
                try:
                    request = urllib.request.Request(
                        url,
                        data=payload,
                        headers={"Content-Type": "application/json"},
                        method="POST",
                    )
                    with urllib.request.urlopen(request, timeout=5) as response:
                        body = json.loads(response.read())
                    token = body.get("accessToken")
                    refresh = body.get("refreshToken")
                    if not isinstance(token, str) or not token or not isinstance(refresh, str) or not refresh:
                        raise ValueError("the login answer carries no token pair")
                    return token, refresh
                except urllib.error.HTTPError as error:
                    if error.code in (400, 401, 403):
                        print(
                            f"home-assistant-grimmory: Grimmory refused the admin login at {url} (HTTP {error.code}); the config entry was not seeded",
                            file=sys.stderr,
                        )
                        return None
                    last = f"HTTP {error.code}"
                except (urllib.error.URLError, OSError, ValueError) as error:
                    last = error
                if time.monotonic() >= deadline:
                    break
                time.sleep(2)
            print(
                f"home-assistant-grimmory: Grimmory at {url} did not answer ({last}); the config entry was not seeded and Home Assistant starts without it",
                file=sys.stderr,
            )
            return None


        def add_entry(document, host, username, token, refresh, title):
            now = datetime.now(timezone.utc).isoformat()
            document["data"]["entries"].append(
                {
                    "created_at": now,
                    "data": {
                        "host": host,
                        "username": username,
                        "token": token,
                        "refresh_token": refresh,
                        "library_id": None,
                        "progress_source": "grimmory",
                    },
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
                    "unique_id": host,
                    "version": 2,
                }
            )


        def main(argv):
            parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
            parser.add_argument("config_dir")
            parser.add_argument("--host", required=True)
            parser.add_argument("--username", required=True)
            parser.add_argument("--password-file", required=True)
            parser.add_argument("--title", required=True)
            parser.add_argument("--wait", type=float, default=60.0)
            options = parser.parse_args(argv[1:])

            config_dir = Path(options.config_dir)
            store = config_dir / ".storage" / STORE_KEY
            document = read_store(store)
            if document is None:
                return 1
            if find_entry(document, options.host) is not None:
                return 0
            try:
                password = Path(options.password_file).read_text().strip()
            except OSError as error:
                print(
                    f"home-assistant-grimmory: the admin password file is not readable ({error!r}); the config entry was not seeded",
                    file=sys.stderr,
                )
                return 0
            if not password or password.startswith("PLACEHOLDER"):
                print(
                    "home-assistant-grimmory: the admin password is empty or a placeholder; the config entry was not seeded",
                    file=sys.stderr,
                )
                return 0
            tokens = login(options.host, options.username, password, options.wait)
            if tokens is None:
                return 0
            add_entry(document, options.host, options.username, tokens[0], tokens[1], options.title)
            storage = store.parent
            storage.mkdir(parents=True, exist_ok=True)
            temporary = store.with_name(store.name + ".tmp")
            temporary.write_text(json.dumps(document, indent=2) + "\n")
            os.chmod(temporary, 0o600)
            owner = config_dir.stat()
            if os.geteuid() == 0:
                os.chown(temporary, owner.st_uid, owner.st_gid)
            temporary.replace(store)
            note("the Grimmory config entry was seeded from the local admin account")
            return 0


        if __name__ == "__main__":
            sys.exit(main(sys.argv))
      '';
      grimmoryEntryStep = [
        "${pkgs.python3}/bin/python"
        "${grimmoryEntryScript}"
        cfg.configDir
        "--host"
        grimmoryUrl
        "--username"
        grimmoryAdminUsername
        "--password-file"
        grimmoryAdminPasswordPath
        "--title"
        grimmoryEntryTitle
      ];

      # Announcements (services.home-assistant.announcements): the Google
      # Cast speaker as a media player, speech from a local Piper server
      # and the action that reads a text on the speaker.
      speech = cfg.announcements;
      speechPort = ports.wyoming-piper;
      speechServer = "home-assistant";
      # The speaker fetches every clip over HTTP from this address: it
      # resolves no LAN name (its resolvers are Google's) and trusts no
      # private certificate. Caddy serves it (the site of this address in
      # modules/nixos/services/caddy.nix) and Home Assistant builds the
      # clip's address from it (homeassistant.internal_url).
      clipAddress = "http://${lanIP}:${toString ports.home-assistant-media}";
      # Home Assistant slugifies a Cast device's name into its entity id:
      # lower case, each run of characters outside a-z and 0-9 as one
      # underscore, none at either end.
      castEntitySlug =
        name:
        let
          parts = lib.split "[^a-z0-9]+" (lib.toLower name);
          words = lib.genList (i: builtins.elemAt parts (i * 2)) ((lib.length parts + 1) / 2);
        in
        lib.concatStringsSep "_" (lib.filter (word: word != "") words);
      speakerEntity = "media_player.${castEntitySlug speech.speaker}";
      # The speech server names its service "piper" (measured, 2026-12-14)
      # and the wyoming integration names the entity after it.
      speechEntity = "tts.${castEntitySlug "piper"}";

      # The Piper voices this module serves from the Nix store: each voice's
      # model and its config, fetched at build time under their hash, so the
      # speech server needs no network at start and the store shows which
      # model speaks. To offer another voice add an entry here: its file
      # paths and sizes are in the catalog wyoming-piper ships (voices.json
      # in its package), and `nix hash file <file>` prints the hashes.
      piperVoices = {
        "en_GB-cori-high" = {
          path = "en/en_GB/cori/high/en_GB-cori-high";
          model = "sha256-RwtN1jTJj4pIUNdib/w9/JB3Riju72YFpt2PiPMKWQM=";
          config = "sha256-nn+1tWcWEsIvPIHL5Gwa6HsDGkYyvLUJ5Jna1vHirew=";
        };
        "en_GB-alba-medium" = {
          path = "en/en_GB/alba/medium/en_GB-alba-medium";
          model = "sha256-H52oCbbaHvQZC7XdbM5PSvgDJ0U56c+eBpMIUVC6w9c=";
          config = "sha256-7UsfAVqKrl6ybUve7XtxLGYPVpig3ZVKpt+ci+YLkAs=";
        };
        "en_GB-jenny_dioco-medium" = {
          path = "en/en_GB/jenny_dioco/medium/en_GB-jenny_dioco-medium";
          model = "sha256-YroYOlBM/NiBbsG1DuhW7TGMzJ3SL9C+3X2DnJXfog4=";
          config = "sha256-LSiAQUXjfPayd9F0F3aaLIT25BVyc2eN/klSQMxuAOk=";
        };
        "en_GB-southern_english_female-low" = {
          path = "en/en_GB/southern_english_female/low/en_GB-southern_english_female-low";
          model = "sha256-8vN67Rs6CTR29xnRN5ugwLGxz28e+ZKI4uv1ApcaB8M=";
          config = "sha256-oa9DMQ+HVhYVBuhJooY9NCqYsIU6+eJDdYHTnpki0OU=";
        };
        "en_GB-vctk-medium" = {
          path = "en/en_GB/vctk/medium/en_GB-vctk-medium";
          model = "sha256-/D2S0maxpsA68qOCFeDu5DDKf7Ng9kHXw9yxfHZwwPM=";
          config = "sha256-jMWnZ4v4k8Nctv3l0IEvt+K2Ph7vVNslCv1SUndHHy0=";
        };
        "en_US-ryan-high" = {
          path = "en/en_US/ryan/high/en_US-ryan-high";
          model = "sha256-s5kNdgbhg+yNv7pwpGBwdPFi3hoMQS4BgNH/YLsVTso=";
          config = "sha256-xtO5jwgxXLS+vw1J1Q/E/0kbUDxkuUDNPVyihUO0gBE=";
        };
        "de_DE-thorsten-high" = {
          path = "de/de_DE/thorsten/high/de_DE-thorsten-high";
          model = "sha256-nfHEPGEUnvmznmGOK4YfvkHh/OqTkLLaxi6HYVc+pPE=";
          config = "sha256-bec0RE5MP54zt+vidG28GbcehfYT55xlrPYjIAuZp2o=";
        };
      };
      # wyoming-piper looks for <voice>.onnx and <voice>.onnx.json in a
      # data directory: both files, flat, under those names. Every voice
      # declared in piperVoices lands in the farm, so the card can name any
      # of them; `announcements.voice` only picks the default.
      piperVoice = pkgs.linkFarm "piper-voices" (
        builtins.concatMap (
          name:
          let
            voice = piperVoices.${name};
          in
          [
            {
              name = "${name}.onnx";
              path = pkgs.fetchurl {
                url = "https://huggingface.co/rhasspy/piper-voices/resolve/main/${voice.path}.onnx";
                hash = voice.model;
              };
            }
            {
              name = "${name}.onnx.json";
              path = pkgs.fetchurl {
                url = "https://huggingface.co/rhasspy/piper-voices/resolve/main/${voice.path}.onnx.json";
                hash = voice.config;
              };
            }
          ]
        ) (builtins.attrNames piperVoices)
      );

      # The Pocket ID client the registry entry declares (below), read back
      # for the assertion that keeps the two halves of the sign-in together.
      pocketIdClient = config.services.integration.home-assistant.oidc or null;
      # `?` first: a half-cleared registration (an empty attrset) must reach
      # the assertion, not an "accessed but has no value" eval error.
      pocketIdClientRegistered =
        pocketIdClient != null
        && builtins.all (field: pocketIdClient ? ${field} && pocketIdClient.${field} != null) [
          "clientId"
          "callbackURLs"
          "isPublic"
          "pkceEnabled"
        ]
        && pocketIdClient.clientId == cfg.pocketId.clientId
        && builtins.elem "${url}/auth/oidc/callback" pocketIdClient.callbackURLs
        && pocketIdClient.isPublic
        && pocketIdClient.pkceEnabled;

      # Watts and kWh through every Shelly device. Both templates walk the
      # sensor domain and keep the sensors whose config entry belongs to the
      # shelly integration, so they never depend on the name the owner gives
      # a plug, and a second Shelly device joins the result.
      #
      # They must iterate states.sensor. Home Assistant re-renders a template
      # when an entity the last render referenced changes, and
      # integration_entities() references nothing: a template built on it
      # renders once against the entities that exist at the start and never
      # notices a plug added in the UI later (2026-12-13, the real plug
      # against a scratch instance: 0.0 W for as long as the instance ran;
      # this form followed it 1.2 s after the add, without a restart).
      #
      # The result is unknown, not 0, until a Shelly device has a numeric
      # sensor of the class. An unknown state has to be rendered as None: the
      # word "unknown" fails Home Assistant's numeric check and is logged as
      # an error at every render (2026.12.1). Readings that are not numbers
      # (an offline plug, a disabled entity just enabled) are left out; a
      # device without a numeric reading makes the result unknown.
      #
      # Power is summed per device. Energy is the largest reading of each
      # device: a Shelly switch exposes its consumed energy once, but also an
      # "energy returned" entity and a disabled "energy consumed" one, all
      # with the energy device class, so a sum over the class would double
      # the moment the owner enables the third (measured 2026-12-13: 0.469
      # kWh before and after enabling it). The largest reading is the
      # consumed total for any load that draws net power; one that feeds
      # energy back needs its own sensor.
      shellyReadings = deviceClass: reduce: ''
        {% set ns = namespace(devices = [], readings = [], total = 0, unknown = false) %}
        {% set sensors = states.sensor | selectattr('attributes.device_class', 'defined') | selectattr('attributes.device_class', 'eq', '${deviceClass}') | list %}
        {% for state in sensors %}
          {% set entry = config_entry_id(state.entity_id) %}
          {% if entry is not none and config_entry_attr(entry, 'domain') == 'shelly' %}
            {% set device = device_id(state.entity_id) %}
            {% if device not in ns.devices %}{% set ns.devices = ns.devices + [device] %}{% endif %}
          {% endif %}
        {% endfor %}
        {% for device in ns.devices %}
          {% set ns.readings = [] %}
          {% for state in sensors if state.entity_id in device_entities(device) %}
            {% if is_number(state.state) %}{% set ns.readings = ns.readings + [state.state | float] %}{% endif %}
          {% endfor %}
          {% if ns.readings %}
            {% set ns.total = ns.total + (ns.readings | ${reduce}) %}
          {% else %}
            {% set ns.unknown = true %}
          {% endif %}
        {% endfor %}
        {% if ns.devices and not ns.unknown %}
          {{ ns.total | round(3) }}
        {% else %}
          {{ none }}
        {% endif %}
      '';
      sumShellyPower = shellyReadings "power" "sum";
      maxShellyEnergy = shellyReadings "energy" "max";
      costOfEnergy = entity: ''
        {% set energy = states('${entity}') %}
        {% if is_number(energy) %}
          {{ ((energy | float(0)) * (states('input_number.electricity_price') | float(0))) | round(2) }}
        {% else %}
          {{ none }}
        {% endif %}
      '';
      costOfPower = hours: ''
        {% set power = states('sensor.metered_plug_power') %}
        {% if is_number(power) %}
          {{ ((power | float(0)) * ${hours} / 1000 * (states('input_number.electricity_price') | float(0))) | round(2) }}
        {% else %}
          {{ none }}
        {% endif %}
      '';

      # ── The displays ────────────────────────────────────────────────────
      # services.display-telemetry samples the monitor and the TV on the
      # host and publishes one JSON object per sample. One command_line
      # sensor reads that file, and every display sensor below reads that
      # sensor in turn. Home Assistant does not read the displays itself: it
      # runs under a closed device policy, and a DDC/CI read needs write
      # access to the display's i2c bus.
      telemetryFile = config.services.display-telemetry.file;
      telemetryEntity = "sensor.display_telemetry";
      inherit (cfg) displays;

      # The sensor's state is the sample time, so it changes with every
      # sample and the sensors below follow it: Home Assistant re-renders a
      # template when an entity the last render referenced changes. A sample
      # older than staleSeconds makes the sensor unavailable, and them with
      # it, so a dead sampler cannot pass old readings off as current.
      telemetrySensor = {
        name = "Display telemetry";
        unique_id = "display_telemetry";
        device_class = "timestamp";
        icon = "mdi:monitor-eye";
        # A missing file (the sampler not started) reads as an empty object.
        # Its missing measured_at needs the default: without it the render
        # raises UndefinedError and the journal takes an error line at every
        # poll for as long as the sampler is away (seen in the scratch
        # instance, 2026-12-15: four lines in ten seconds).
        command = "${pkgs.coreutils}/bin/cat ${telemetryFile} 2>/dev/null || echo {}";
        command_timeout = 5;
        json_attributes = [ "displays" ];
        availability = ''
          {{ as_timestamp(now()) - (value_json.measured_at | default(0) | float(0)) < ${toString displays.staleSeconds} }}
        '';
        value_template = "{{ (value_json.measured_at | default(0) | float(0)) | timestamp_local }}";
        scan_interval.seconds = 15;
      };

      # The Jinja prologue of a display template: the sample's object of one
      # display, and inside it what the display reported over DDC/CI. Either
      # is an empty object when the sample has none: no sample yet, the
      # display absent, the display silent.
      displayOf = connector: ''
        {% set display = (state_attr('${telemetryEntity}', 'displays') | default({}, true))['${connector}'] | default({}) %}
      '';
      readingsOf = connector: ''
        ${displayOf connector}
        {% set reading = display['ddc'] | default({}, true) %}
      '';
      # One DDC/CI reading as the sensor's state, or none.
      readingOf = connector: key: ''
        ${readingsOf connector}
        {{ reading['${key}'] if reading['${key}'] is defined else none }}
      '';
      # What a display is doing with this host's picture, from the kernel's
      # view of its connector and from what the display itself reports over
      # DDC/CI:
      #   showing      the desktop sends a picture and the display shows it
      #   other-input  the display is on, showing another device's input
      #   asleep       the desktop sends a picture and the display ignores it
      #                (standby, or switched off at its own button: measured
      #                2026-12-14, the monitor then still answers DDC/CI,
      #                draws 0.0 W, and its connector still reads dpms On)
      #   silent       the desktop sends a picture and the display does not answer
      #   unreadable   the desktop sends a picture and the sampler cannot open
      #                the display's i2c bus (the udev rule was not applied to
      #                the device node, or the connector has no bus): a fault
      #                of this host, not of the display
      #   blank        the display is connected and the desktop sends nothing
      #   absent       the display is not connected: off, unplugged
      # The kernel's view alone cannot tell "showing" from "asleep": both
      # read connected, enabled and dpms On. A display without DDC/CI (the
      # first argument false) is classified from the kernel's view only,
      # unless its second argument, a template expression, says the display
      # is not answering. The sampler tells "unreadable" from "silent" in
      # the sample's ddc_error.
      #
      # The television is that display. With "Turn On Via WiFi" on in its
      # network settings (since 2026-12-20) its connector also reads
      # connected, enabled and dpms On while the set is in standby, because
      # the set keeps the link alive to be woken (measured that day: two
      # standby windows of 2.5 and 4.5 minutes, DP-2 connected throughout
      # while the set answered neither ping nor SSH). So the state asks the
      # set's own integration: its media player reads "on" while the set is
      # up, and "off" or "unavailable" in standby. Without that entity (the
      # set is not paired) the kernel's view is all there is, as before.
      tvAwake = "states.${displays.tvEntity} is none or states('${displays.tvEntity}') == 'on'";
      displayStateOf = readsDdc: awakeWhen: connector: ''
        ${readingsOf connector}
        {% if not display['connected'] | default(false) %}
          absent
        {% elif not display['enabled'] | default(false) or display['dpms'] | default("") != "On" %}
          blank
        {% elif not ${lib.boolToString readsDdc} %}
          {% if ${awakeWhen} %}
            showing
          {% else %}
            asleep
          {% endif %}
        {% elif display['ddc_error'] | default("") in ["permission", "no-bus"] %}
          unreadable
        {% elif reading['power_mode'] | default("") == "on" and (reading['input'] | default("")).startswith("DisplayPort") %}
          showing
        {% elif reading['power_mode'] | default("") == "on" %}
          other-input
        {% elif reading['power_mode'] | default("") in ["standby", "off"] %}
          asleep
        {% else %}
          silent
        {% endif %}
      '';
      telemetryAvailable = "{{ states('${telemetryEntity}') not in ['unknown', 'unavailable'] }}";

      displaySensors = [
        {
          name = "Monitor state";
          unique_id = "monitor_state";
          icon = "mdi:monitor";
          availability = telemetryAvailable;
          state = displayStateOf true "true" displays.monitorConnector;
        }
        {
          name = "TV state";
          unique_id = "tv_state";
          icon = "mdi:television";
          availability = telemetryAvailable;
          state = displayStateOf false tvAwake displays.tvConnector;
        }
        {
          name = "Monitor brightness";
          unique_id = "monitor_brightness";
          unit_of_measurement = "%";
          state_class = "measurement";
          icon = "mdi:brightness-6";
          availability = telemetryAvailable;
          state = readingOf displays.monitorConnector "brightness";
        }
        {
          name = "Monitor input source";
          unique_id = "monitor_input_source";
          icon = "mdi:video-input-hdmi";
          availability = telemetryAvailable;
          state = readingOf displays.monitorConnector "input";
        }
        {
          # What the monitor itself reports: on, standby or off. The plug
          # reads 0.0 W in both of the latter.
          name = "Monitor power mode";
          unique_id = "monitor_power_mode";
          icon = "mdi:power";
          availability = telemetryAvailable;
          state = readingOf displays.monitorConnector "power_mode";
        }
        {
          # The monitor's own usage counter (VCP 0xC0, hours). What it counts
          # is the monitor's decision: it rose by two between 12:54 and 23:19
          # on 2026-12-14 while the monitor showed a picture for under two of
          # those hours. It is not "hours showing".
          name = "Monitor usage hours";
          unique_id = "monitor_usage_hours";
          unit_of_measurement = "h";
          state_class = "total_increasing";
          icon = "mdi:timer-outline";
          availability = telemetryAvailable;
          state = readingOf displays.monitorConnector "usage_hours";
        }
        {
          name = "Monitor firmware";
          unique_id = "monitor_firmware";
          icon = "mdi:chip";
          availability = telemetryAvailable;
          state = readingOf displays.monitorConnector "firmware";
        }
        {
          # What the monitor reports about its picture, as attributes of one
          # sensor. The names are decoded after the DDC map of another
          # Realtek-era LG (the sampler says which): they fit this monitor's
          # defaults, but nobody has compared them with its OSD yet.
          name = "Monitor picture mode";
          unique_id = "monitor_picture_mode";
          icon = "mdi:palette-swatch-variant";
          availability = telemetryAvailable;
          state = readingOf displays.monitorConnector "picture_mode";
          attributes = {
            response_time = readingOf displays.monitorConnector "response_time";
            adaptive_sync = readingOf displays.monitorConnector "adaptive_sync";
            black_stabilizer = readingOf displays.monitorConnector "black_stabilizer";
            gamma_mode = readingOf displays.monitorConnector "gamma_mode";
            color_preset = readingOf displays.monitorConnector "color_preset";
            energy_saving_code = readingOf displays.monitorConnector "energy_saving_code";
          };
        }
      ];

      plugLoadSensor = {
        name = "Metered plug load";
        unique_id = "metered_plug_load";
        device_class = "power";
        icon = "mdi:power-plug";
        availability = "{{ is_number(states('sensor.metered_plug_power')) }}";
        state = "{{ states('sensor.metered_plug_power') | float(0) >= ${toString displays.loadWatts} }}";
      };

      # Hours an entity spent in a state, from the recorder. "today" starts
      # at local midnight; "week" is the last seven days.
      hoursInState = entity: state: name: uniqueId: period: {
        platform = "history_stats";
        inherit name;
        unique_id = uniqueId;
        entity_id = entity;
        state = [ state ];
        type = "time";
        start =
          if period == "today" then
            "{{ now().replace(hour=0, minute=0, second=0) }}"
          else
            "{{ now() - timedelta(days = 7) }}";
        end = "{{ now() }}";
      };
      hoursSensors = [
        (hoursInState "binary_sensor.metered_plug_load" "on" "Metered plug hours under load today"
          "metered_plug_hours_under_load_today"
          "today"
        )
        (hoursInState "binary_sensor.metered_plug_load" "on" "Metered plug hours under load last 7 days"
          "metered_plug_hours_under_load_last_7_days"
          "week"
        )
        (hoursInState "sensor.monitor_state" "showing" "Monitor hours showing today"
          "monitor_hours_showing_today"
          "today"
        )
        (hoursInState "sensor.monitor_state" "showing" "Monitor hours showing last 7 days"
          "monitor_hours_showing_last_7_days"
          "week"
        )
        (hoursInState "sensor.tv_state" "showing" "TV hours showing today" "tv_hours_showing_today" "today")
        (hoursInState "sensor.tv_state" "showing" "TV hours showing last 7 days"
          "tv_hours_showing_last_7_days"
          "week"
        )
      ];

      # The HTTP settings, rendered into Home Assistant's own store
      # (httpStore below), never into YAML: see the header.
      monitorTag = cfg.monitorTag;

      httpConfig = {
        server_host = "127.0.0.1";
        server_port = port;
        # Caddy is the only client; without these two keys every browser
        # shares the proxy's address.
        use_x_forwarded_for = true;
        trusted_proxies = [
          "127.0.0.1"
          "::1"
        ];
      };

      haConfig = {
        homeassistant = {
          name = "Home";
          unit_system = "metric";
          currency = "PLN";
          country = "PL";
          internal_url = if speech.enable then clipAddress else url;
          external_url = url;
        };
        default_config = { };
        # Written as a list here, never through automations.yaml: the
        # upstream module renders exactly this attribute set, so a file in
        # the state directory that nothing includes is never read. The
        # 2026-12-15 "Toggle Monitor Power" sat in that file with no
        # automation key above it, and no automation entity existed until
        # this entry (the post-deploy battery reads the entity).
        automation = lib.optional monitorTag.enable {
          id = "toggle_monitor_power";
          alias = "Toggle Monitor Power";
          mode = "single";
          triggers = [
            {
              trigger = "tag";
              tag_id = monitorTag.tagId;
            }
          ];
          actions = [
            {
              action = "switch.toggle";
              target.entity_id = monitorTag.plug;
            }
          ];
        };
        # Sensor history keeps 3650 days (~10 years). The recorder's schema
        # default is 10 (CONF_PURGE_KEEP_DAYS, recorder/__init__.py of the
        # locked 2026.12.1 package), and with default_config alone that is
        # what applied. This instance records ~8.7k states in 2 days, so ten
        # years is ~5 GB of SQLite. The only literal "forever" is
        # auto_purge = false, which never prunes anything, so the floor is a
        # decade and purge keeps running above it.
        recorder.purge_keep_days = 3650;
        input_number.electricity_price = {
          name = "Electricity price";
          mode = "box";
          unit_of_measurement = "PLN/kWh";
          min = 0;
          max = 10;
          step = 0.01;
          initial = cfg.energyPrice;
          icon = "mdi:cash";
        };
        template = {
          sensor = [
            {
              name = "Metered plug power";
              unique_id = "metered_plug_power";
              unit_of_measurement = "W";
              device_class = "power";
              state_class = "measurement";
              state = sumShellyPower;
            }
            {
              name = "Metered plug energy";
              unique_id = "metered_plug_energy";
              unit_of_measurement = "kWh";
              device_class = "energy";
              state_class = "total_increasing";
              state = maxShellyEnergy;
            }
            {
              name = "Metered plug cost today";
              unique_id = "metered_plug_cost_today";
              unit_of_measurement = "PLN";
              state = costOfEnergy "sensor.metered_plug_energy_daily";
            }
            {
              name = "Metered plug cost this month";
              unique_id = "metered_plug_cost_this_month";
              unit_of_measurement = "PLN";
              state = costOfEnergy "sensor.metered_plug_energy_monthly";
            }
            {
              # 24 h: what the load behind the plug costs per day if it never
              # switches off. Read it while the display is in the state in
              # question.
              name = "Metered plug cost per day at current power";
              unique_id = "metered_plug_cost_per_day";
              unit_of_measurement = "PLN";
              state = costOfPower "24";
            }
            {
              # 730.5 h: the mean month.
              name = "Metered plug cost per month at current power";
              unique_id = "metered_plug_cost_per_month";
              unit_of_measurement = "PLN";
              state = costOfPower "730.5";
            }
          ]
          ++ displaySensors;
        }
        // (lib.optionalAttrs displays.enable { binary_sensor = [ plugLoadSensor ]; });
        utility_meter = builtins.listToAttrs (
          map
            (cycle: {
              name = "metered_plug_energy_${cycle}";
              value = {
                source = "sensor.metered_plug_energy";
                name = "Metered plug energy ${cycle}";
                inherit cycle;
              };
            })
            [
              "hourly"
              "daily"
              "monthly"
            ]
        );
        # The dashboard of the metered sensors (https://hass.home.lan/energy-cost).
        # YAML mode: the file is rendered from Nix and linked into the state
        # directory, so it follows every generation and a rebuilt instance
        # gets it back without a UI step.
        lovelace.dashboards = {
          "energy-cost" = {
            mode = "yaml";
            filename = dashboardFile;
            title = "Energy cost";
            icon = "mdi:cash";
            show_in_sidebar = true;
            require_admin = false;
          };
        }
        // (lib.optionalAttrs cfg.airspace.enable {
          "airspace-3d" = {
            mode = "yaml";
            filename = airspaceFile;
            title = "Airspace";
            icon = "mdi:airplane";
            show_in_sidebar = true;
            require_admin = false;
          };
        });
      }
      // (lib.optionalAttrs displays.enable {
        command_line = [ { sensor = telemetrySensor; } ];
        sensor = hoursSensors;
      })
      // televisionConfig
      // announcementConfig
      // scriptConfig
      // pocketIdConfig;

      # The Pocket ID sign-in as the auth_oidc custom component reads it.
      pocketIdConfig = lib.optionalAttrs cfg.pocketId.enable {
        auth_oidc = {
          client_id = cfg.pocketId.clientId;
          discovery_url = "https://auth.${domain}/.well-known/openid-configuration";
          display_name = "Pocket ID";
          features = {
            # No welcome page: the login page goes straight to Pocket ID.
            default_redirect = true;
            # A Pocket ID identity never gets an account of its own. The one
            # whose username equals a password account's is linked to that
            # account by its first sign-in (here: the owner's, "lars");
            # every other identity is denied.
            require_existing_user = true;
            automatic_user_linking = true;
            # The public address is https, whatever the hop from Caddy
            # says: Pocket ID accepts only the https callback registered
            # for the client.
            force_https = true;
          };
        };
      };

      # The announcements: a helper that holds the text to say and the
      # action that reads it on the speaker. The action takes the text as
      # its one field and falls back to the helper, so the dashboard button
      # (no field) and an API call (with the field) share it.
      announcementConfig = lib.optionalAttrs speech.enable {
        input_text.announcement = {
          name = "Announcement";
          icon = "mdi:speaker-message";
          initial = "";
          max = 200;
        };
      };

      # The scripts, one action each under the key Home Assistant derives
      # its id from (script.<key>). Both are built in this one attrset: two
      # attrsets joined with `//` that each carry a `script` key leave only
      # the right one's scripts.
      #
      # The television's turn-on (displays.enable): "Turn On Via WiFi" on
      # in the set's network settings leaves its Wi-Fi interface listening
      # for a magic packet in standby, and the set's own log names the wake
      # `reason(wakeOnWiFi)` (2026-12-20: one packet round woke the set
      # within five seconds after 4.5 minutes of standby). The packet goes
      # to both broadcast addresses on the two wake-on-LAN ports, twice with
      # a pause: one packet round sent about a minute after the set was
      # switched off did not wake it (cause not established).
      # docs/services/display-telemetry.md, "Waking the television".
      scriptConfig = lib.optionalAttrs (speech.enable || displays.enable) {
        script =
          lib.optionalAttrs speech.enable {
            announce = {
              alias = "Announce on the speaker";
              icon = "mdi:speaker-message";
              # Queued, not single: a second call waits for the first clip to
              # end. Single would drop it while one is playing.
              mode = "queued";
              max = 10;
              fields = {
                message = {
                  name = "Message";
                  description = "What the speaker says. Left empty: the Announcement helper's text.";
                  required = false;
                  # An empty body: the gate refuses `text:` with nothing under
                  # it ("Only one type can be specified").
                  selector.text = {
                    type = "text";
                  };
                };
              };
              sequence = [
                {
                  action = "tts.speak";
                  target.entity_id = speechEntity;
                  data = {
                    media_player_entity_id = speakerEntity;
                    message = "{{ message | default(states('input_text.announcement'), true) }}";
                    options.voice = speech.voice;
                    options.speaker = lib.mkIf (speech.voiceSpeaker != null) speech.voiceSpeaker;
                  };
                }
              ];
            };
          }
          // lib.optionalAttrs displays.enable {
            turn_on_television = {
              alias = "Turn on the television";
              icon = "mdi:power";
              mode = "single";
              sequence = [
                (magicPacket "255.255.255.255" 9)
                (magicPacket "192.168.1.255" 9)
                {
                  delay.seconds = 3;
                }
                (magicPacket "255.255.255.255" 7)
                (magicPacket "192.168.1.255" 7)
                {
                  delay.seconds = 14;
                }
                {
                  # The dashboard takes the screen where the home screen of LG would be: the boot hook opens it when
                  # the set starts, this opens it when the set wakes. The call is the set's application manager with
                  # the id of the browser and the page in its params (read on the set on 2026-12-25: the browser
                  # then shows that page; the service "system.launcher" does not exist there). The integration asks
                  # with its own key; a step that fails (a key without the right to launch, a connection not back
                  # yet) ends the tile well.
                  continue_on_error = true;
                  action = "webostv.command";
                  target.entity_id = displays.tvEntity;
                  data = {
                    command = "com.webos.applicationManager/launch";
                    payload = {
                      id = "io.github.sarahahzub.chromium";
                      params.target = televisionFacts.dashboard;
                    };
                  };
                }
              ];
            };
          };
      };

      # The television is woken through wake_on_lan, the integration that
      # owns the service the script above calls; its YAML is empty.
      televisionConfig = lib.optionalAttrs displays.enable { wake_on_lan = { }; };

      # One magic packet for the television: wake_on_lan sends it as one
      # UDP datagram to the broadcast address and port given.
      magicPacket = address: port: {
        action = "wake_on_lan.send_magic_packet";
        data = {
          mac = displays.tvMac;
          broadcast_address = address;
          broadcast_port = port;
        };
      };

      customComponents =
        lib.optionals cfg.pocketId.enable [
          pkgs.home-assistant-custom-components.auth_oidc
        ]
        # The Airspace dashboard reads the sensor of the Flightradar24
        # integration (services.home-assistant.airspace). The package is
        # nixpkgs', so a lock wave carries its updates; the unit gets its
        # dependencies through the upstream module's extraPackages.
        ++ lib.optionals cfg.airspace.enable [ pkgs.home-assistant-custom-components.flightradar24 ]
        # The touchpad card of the browser remote
        # (services.home-assistant.television-browser): webos_pointer keeps one
        # pointer socket open per set through the stock webostv integration's
        # own pairing and serves the card. Pinned in
        # pkgs/home-assistant-webos-pointer.nix; it declares no requirement.
        ++ lib.optionals cfg.television-browser.enable [
          (pkgs.callPackage ../../../pkgs/home-assistant-webos-pointer.nix { })
        ]
        # Grimmory (services.grimmory): the integration reads the ebook
        # library over its loopback API. Pinned in
        # pkgs/home-assistant-grimmory.nix; its only dependencies (aiohttp,
        # probatio) are Home Assistant's own. The config entry is seeded by
        # a root ExecStartPre step of the unit from the sops admin
        # credentials when it is missing (grimmoryEntryScript below).
        ++ lib.optionals grimmoryEnabled [
          (pkgs.callPackage ../../../pkgs/home-assistant-grimmory.nix { })
        ];

      # The domains of the custom components, as their package directories
      # carry them (the same read the link farm below makes).
      customComponentDomains = lib.concatMap (
        component: builtins.attrNames (builtins.readDir "${component}/custom_components")
      ) customComponents;

      # The custom components in the layout the unit links them into Home
      # Assistant's config dir (one entry per component domain), for the
      # config gate: without them the check rejects the YAML key of a
      # custom component as an unknown integration.
      customComponentsDir = pkgs.linkFarm "home-assistant-custom-components" (
        lib.concatMap (
          component:
          lib.mapAttrsToList (domain: _: {
            name = domain;
            path = "${component}/custom_components/${domain}";
          }) (builtins.readDir "${component}/custom_components")
        ) customComponents
      );

      dashboardFile = "energy-cost.yaml";

      # Every dashboard in YAML mode, from the configuration as it is merged
      # (this module's two and those of the health, sleep and browser
      # modules). Its file is rendered under /etc/home-assistant and linked
      # into the state directory before every start, below; a dashboard that
      # is declared without its file rendered fails the evaluation.
      yamlDashboards = builtins.filter (
        dashboard: (dashboard.mode or null) == "yaml" && lib.isString (dashboard.filename or null)
      ) (builtins.attrValues (cfg.config.lovelace.dashboards or { }));

      dashboardLinkCommands = lib.concatMapStringsSep "\n" (dashboard: ''
        if [ -e /etc/home-assistant/${dashboard.filename} ] && { [ ! -e ${cfg.configDir}/${dashboard.filename} ] || [ -L ${cfg.configDir}/${dashboard.filename} ]; }; then
          ln -sfn /etc/home-assistant/${dashboard.filename} ${cfg.configDir}/${dashboard.filename}
        fi
      '') yamlDashboards;

      dashboardFilesNotRendered = builtins.filter (
        file: !(config.environment.etc ? "home-assistant/${file}")
      ) (map (dashboard: dashboard.filename) yamlDashboards);
      heading = text: {
        type = "heading";
        heading = text;
        heading_style = "title";
      };
      tile = entity: name: {
        type = "tile";
        inherit entity name;
      };
      energyCostDashboard = {
        title = "Energy cost";
        views = [
          {
            title = "Cost";
            type = "sections";
            sections = [
              {
                type = "grid";
                cards = [
                  (heading "If the display ran like this all the time")
                  (tile "sensor.metered_plug_power" "Power now")
                  (tile "sensor.metered_plug_cost_per_day_at_current_power" "Cost per day")
                  (tile "sensor.metered_plug_cost_per_month_at_current_power" "Cost per month")
                ];
                grid_options = {
                  columns = 12;
                  rows = 4;
                };
              }
              {
                type = "grid";
                cards = [
                  (heading "What it really used")
                  (tile "sensor.metered_plug_energy_daily" "Energy today")
                  (tile "sensor.metered_plug_energy_monthly" "Energy this month")
                  (tile "sensor.metered_plug_cost_today" "Cost today")
                  (tile "sensor.metered_plug_cost_this_month" "Cost this month")
                  (tile "input_number.electricity_price" "Price per kWh")
                ];
                grid_options = {
                  columns = 12;
                  rows = 6;
                };
              }
            ];
          }
          {
            title = "History";
            type = "sections";
            sections = [
              {
                type = "grid";
                cards = [
                  {
                    type = "statistics-graph";
                    title = "Energy per day";
                    entities = [
                      {
                        entity = "sensor.metered_plug_energy_daily";
                        name = "Energy per day";
                      }
                    ];
                    period = "day";
                    stat_types = [ "change" ];
                  }
                  {
                    type = "history-graph";
                    title = "Power, last two days";
                    entities = [
                      {
                        entity = "sensor.metered_plug_power";
                        name = "Power";
                      }
                    ];
                    hours_to_show = 48;
                  }
                ];
                grid_options = {
                  columns = 12;
                  rows = 12;
                };
              }
            ];
          }
        ]
        ++ lib.optionals displays.enable [
          {
            title = "Displays";
            type = "sections";
            sections = [
              {
                type = "grid";
                cards = [
                  (heading "The monitor")
                  (tile "sensor.monitor_state" "State")
                  (tile "sensor.monitor_brightness" "Brightness")
                  (tile "sensor.monitor_input_source" "Input source")
                  (tile "sensor.monitor_power_mode" "Power mode")
                  (tile "sensor.monitor_picture_mode" "Picture mode")
                  (tile "binary_sensor.metered_plug_load" "Plug under load")
                ];
                grid_options = {
                  columns = 12;
                  rows = 6;
                };
              }
              {
                type = "grid";
                cards = [
                  (heading "How long")
                  (tile "sensor.monitor_hours_showing_today" "Monitor showing today")
                  (tile "sensor.monitor_hours_showing_last_7_days" "Monitor showing, last 7 days")
                  (tile "sensor.metered_plug_hours_under_load_today" "Plug under load today")
                  (tile "sensor.metered_plug_hours_under_load_last_7_days" "Plug under load, last 7 days")
                  (tile "sensor.monitor_usage_hours" "Monitor's usage counter")
                ];
                grid_options = {
                  columns = 12;
                  rows = 5;
                };
              }
              {
                type = "grid";
                cards = [
                  (heading "The TV")
                  (tile "sensor.tv_state" "State")
                  (tile "sensor.tv_hours_showing_today" "Showing today")
                  (tile "sensor.tv_hours_showing_last_7_days" "Showing, last 7 days")
                  {
                    type = "button";
                    entity = "script.turn_on_television";
                    name = "Turn on";
                    tap_action.action = "toggle";
                  }
                  (heading "About")
                  (tile "sensor.monitor_firmware" "Monitor firmware")
                  (tile "sensor.display_telemetry" "Last sample")
                ];
                grid_options = {
                  columns = 12;
                  rows = 4;
                };
              }
            ];
          }
        ]
        ++ lib.optionals speech.enable [
          {
            title = "Speaker";
            # The Overview's "Speaker" shortcut opens this view by name. A
            # view without a path is reached by its index, and the next view
            # inserted before it would move that.
            path = "speaker";
            type = "sections";
            sections = [
              {
                type = "grid";
                cards = [
                  (heading "Announcements")
                  # No text feature: the deployed frontend (home-assistant-frontend 20261125.5) has
                  # none, and one it does not know is a red "Configuration error" chip (2026-12-16).
                  {
                    type = "tile";
                    entity = "input_text.announcement";
                    name = "Text to say";
                  }
                  {
                    type = "button";
                    entity = "script.announce";
                    name = "Announce";
                    tap_action.action = "toggle";
                  }
                  (heading "The speaker")
                  {
                    type = "media-control";
                    entity = speakerEntity;
                  }
                ];
                grid_options = {
                  columns = 12;
                  rows = 5;
                };
              }
            ];
          }
        ];
      };
      dashboardYaml = (pkgs.formats.yaml { }).generate dashboardFile energyCostDashboard;
      # The Airspace dashboard (/airspace-3d): one panel view with the Airspace 3D
      # card, which draws the flights of the Flightradar24 integration over 3D
      # terrain around the home. The card reads the entity
      # sensor.flightradar24_current_in_area by default (the integration fixes
      # that id) and takes the home position from Home Assistant, so neither
      # is named here, and neither may be: the coordinates of the home are
      # sops secrets and this repository is public. YAML mode, like the
      # Energy cost dashboard.
      airspaceFile = "airspace.yaml";
      airspaceCard = cfg.airspace.cardPackage;
      airspaceCardFile = "${airspaceCard}/${airspaceCard.entrypoint or "${airspaceCard.pname}.js"}";
      airspaceDashboard = {
        title = "Airspace";
        views = [
          {
            # A panel view shows one card, edge to edge.
            type = "panel";
            cards = [
              (
                {
                  type = "custom:airspace-3d-card";
                  # The card's own defaults are miles (3, 5 and 10); this
                  # deployment is metric (unit_system above).
                  ring_unit = "km";
                  rings = [
                    5
                    10
                    20
                  ];
                }
                // cfg.airspace.card
                // {
                  type = "custom:airspace-3d-card";
                }
              )
            ];
          }
        ];
      };
      airspaceYaml = (pkgs.formats.yaml { }).generate airspaceFile airspaceDashboard;
      # The dashboard resources Nix registers: the custom element the file
      # defines, the package the unit links under the config dir's www (served
      # at /local) and the URL the frontend loads. /local is served with a
      # month of cache, so the query of the URL is the store hash of the
      # package: a file that changed is fetched again, a version that did
      # not change the file is not.
      lovelaceResources = lib.optionals cfg.airspace.enable [
        (rec {
          card = "airspace-3d-card";
          package = airspaceCard;
          file = airspaceCardFile;
          directory = "community/${card}";
          url = "/local/${directory}/${baseNameOf file}?${lib.substring 0 32 (baseNameOf package)}";
          type = "module";
          # Home Assistant gives a resource it creates itself a random id; this
          # one is fixed, so a rebuilt instance gets the same entry.
          id = lib.substring 0 32 (builtins.hashString "sha256" "/local/${directory}/${baseNameOf file}");
        })
      ];
      # Every `custom:` card type the dashboards name, wherever it sits. Only
      # the browser knows whether the module of a custom card is loaded and
      # defines its element: one that is not shows "Custom element doesn't
      # exist" and fails nothing at build time. The config check below
      # resolves each against the resource files registered above.
      customCardTypes =
        let
          collect =
            value:
            let
              named = value.type or null;
            in
            if builtins.isAttrs value then
              (lib.optionals (builtins.isString named && lib.hasPrefix "custom:" named) [
                (lib.removePrefix "custom:" named)
              ])
              ++ lib.concatMap collect (builtins.attrValues value)
            else if builtins.isList value then
              lib.concatMap collect value
            else
              [ ];
        in
        lib.unique (
          collect energyCostDashboard
          ++ lib.optionals cfg.airspace.enable (collect airspaceDashboard)
          # What the other dashboard modules register (the browser remote's
          # touchpad): the module that renders the dashboard names the type.
          ++ map (card: card.type) cfg.customCards
        );
      customCardFiles = builtins.listToAttrs (
        map (resource: lib.nameValuePair resource.card resource.file) lovelaceResources
        ++ map (card: lib.nameValuePair card.type card.file) cfg.customCards
      );
      # Every entity id the dashboard names, wherever it sits in the config.
      dashboardEntities =
        let
          collect =
            value:
            if builtins.isAttrs value then
              (lib.optional (value ? entity) value.entity)
              ++ lib.concatMap collect (builtins.attrValues (builtins.removeAttrs value [ "entity" ]))
            else if builtins.isList value then
              lib.concatMap collect value
            else
              [ ];
        in
        collect energyCostDashboard;
      # Every feature type the dashboard names: the `type` of each entry of a
      # `features` list, wherever the list sits. The type keys of cards,
      # sections and views name no feature and are not collected. Only the
      # frontend knows which types exist (it registers them in its JS and
      # publishes no list the config check reads), so a name it does not have
      # renders as a red "Configuration error" chip and fails nothing at
      # build time (2026-12-16: "text-input", every gate green). Collected
      # here as names; the config check below resolves each against the
      # deployed frontend package.
      dashboardFeatureTypes =
        let
          collect =
            value:
            if builtins.isAttrs value then
              # A `features` list is read here and not walked again: an entry
              # that is not an attribute set names no type.
              (lib.optionals (builtins.isList (value.features or null)) (
                lib.filter builtins.isString (
                  map (feature: feature.type or null) (lib.filter builtins.isAttrs value.features)
                )
              ))
              ++ lib.concatMap collect (builtins.attrValues (builtins.removeAttrs value [ "features" ]))
            else if builtins.isList value then
              lib.concatMap collect value
            else
              [ ];
        in
        collect energyCostDashboard;
      # The entity ids Home Assistant derives from the names above: lower
      # case, spaces as underscores.
      entitySlug = name: lib.toLower (lib.replaceStrings [ " " ] [ "_" ] name);
      # Every entity id this module defines, whichever YAML key it sits in:
      # the dashboard may only name these.
      moduleEntities =
        # `or [ ]` so that a template key a merge dropped reaches the
        # dashboard assertion below with its message, and not an eval error.
        map (sensor: "sensor.${entitySlug sensor.name}") (haConfig.template.sensor or [ ])
        ++ map (meter: "sensor.${entitySlug meter.name}") (builtins.attrValues haConfig.utility_meter)
        ++ map (sensor: "binary_sensor.${entitySlug sensor.name}") (haConfig.template.binary_sensor or [ ])
        ++ map (entry: "sensor.${entitySlug entry.sensor.name}") (haConfig.command_line or [ ])
        ++ map (sensor: "sensor.${entitySlug sensor.name}") (haConfig.sensor or [ ])
        ++ [ "input_number.electricity_price" ]
        # The television's turn-on is a script of this module (scriptConfig).
        ++ lib.optionals cfg.displays.enable [ "script.turn_on_television" ]
        # The speaker's media player comes from the Cast entry the runbook
        # creates once; the module names its id, so the dashboard may name it.
        ++ lib.optionals speech.enable [
          "input_text.announcement"
          "script.announce"
          speakerEntity
        ];

      # The entities a tile or a label of the Overview may name: every entity
      # id the merged configuration defines (this module's and the health
      # module's: the health module's statistics sensors, such as
      # sensor.weight_change_in_7_days, are in the merged config and not in
      # haConfig), each under the id Home Assistant derives from its name and,
      # for a template sensor, under the id it chooses (default_entity_id).
      entityIdsOf =
        ha:
        map (sensor: "sensor.${entitySlug sensor.name}") (ha.template.sensor or [ ])
        ++ map (meter: "sensor.${entitySlug meter.name}") (builtins.attrValues (ha.utility_meter or { }))
        ++ map (sensor: "binary_sensor.${entitySlug sensor.name}") (ha.template.binary_sensor or [ ])
        ++ map (entry: "sensor.${entitySlug entry.sensor.name}") (ha.command_line or [ ])
        ++ map (sensor: "sensor.${entitySlug sensor.name}") (ha.sensor or [ ])
        ++ map (sensor: sensor.default_entity_id) (
          lib.filter (sensor: (sensor.default_entity_id or null) != null) (ha.template.sensor or [ ])
        );
      overviewKnownEntities =
        moduleEntities ++ entityIdsOf cfg.config ++ lib.optionals sleepEnabled [ sleepCfg.stateEntity ];
      # The dashboards a shortcut of the Overview may open: this module's
      # Energy cost dashboard, its Airspace dashboard, the health module's,
      # and Home Assistant's own Energy dashboard when the unit seeds it.
      overviewDashboards = [
        "/energy-cost"
      ]
      ++ lib.optionals cfg.airspace.enable [ "/airspace-3d" ]
      ++ lib.optionals healthEnabled [ "/health-overview" ]
      ++ lib.optionals browserEnabled [ "/tv-browser" ]
      ++ lib.optionals cfg.energyDashboard.enable [ "/energy" ]
      ++ lib.optionals sleepEnabled [ sleepCfg.dashboardPath ];

      # The services the script actions name, for the config gate. The config
      # check validates the shape of an action and never the service it
      # calls: with action = "tts.speakx" it passed and the script would fail
      # with "Service not found" at every call (2026-12-15). Collected here,
      # from the configuration Nix renders, as names; the config check below
      # resolves each against the deployed package.
      scriptActions =
        let
          # The keys of an action that hold more actions: the layout Home
          # Assistant itself validates (helpers/script.py, _NESTED_BLOCKS):
          # the sequence, if/then/else, choose with its default, repeat,
          # parallel. data and target hold none.
          nested = [
            "sequence"
            "then"
            "else"
            "default"
            "choose"
            "repeat"
            "parallel"
          ];
          # Every action under a node, each with the script it sits in.
          actionsIn =
            script: node:
            if builtins.isList node then
              builtins.concatMap (actionsIn script) node
            else if builtins.isAttrs node then
              (
                # `action` since 2024.10, `service` before; a template is a
                # string too and the gate tells it apart.
                let
                  target = if node ? action then node.action else node.service or null;
                in
                lib.optional (builtins.isString target) {
                  inherit script;
                  action = target;
                }
              )
              ++ builtins.concatMap (key: actionsIn script (node.${key} or null)) nested
            else
              [ ];
          scripts = if builtins.isAttrs (cfg.config.script or { }) then cfg.config.script else { };
        in
        {
          # The scripts the configuration declares: each one is a service
          # script.<name> at runtime that no services.yaml lists.
          scripts = builtins.attrNames scripts;
          actions = builtins.concatMap (
            name:
            actionsIn "script.${name}" (
              if builtins.isAttrs scripts.${name} then scripts.${name}.sequence or [ ] else [ ]
            )
          ) (builtins.attrNames scripts);
        };

      # Home Assistant's own config check (what `hass --script check_config`
      # runs) without the CLI wrapper around it. Reads every class the
      # check can report, and installs nothing.
      configCheckScript = pkgs.writeText "home-assistant-config-check.py" ''
        """Build-time gate over the configuration.yaml the home-assistant unit starts from.

        Runs Home Assistant's own config check (the function behind
        `hass --script check_config`) at the version being deployed.

        Fails on every class the check can produce:
          - errors it collects (result["except"]),
          - warnings it collects (result["warn"]),
          - "Invalid config for ..." and any other ERROR or CRITICAL log record
            (some component schemas only log their rejection),
          - a component configuration.yaml names that the check did not validate,
          - an integration listed in services.home-assistant.extraComponents
            that Home Assistant cannot load together with its config flow
            (the owner adds those in the UI; the YAML never names them),
          - a template that reads integration_entities() (it renders once and
            never follows an integration added in the UI),
          - a script action that names, not as a template, a service the
            deployed package has not and no declared script answers to (the
            config check validates the shape of an action, not the service
            it calls),
          - a dashboard feature type the deployed frontend does not have
            (the config check reads no dashboard, and the frontend shows a
            feature it does not know as a red "Configuration error" chip),
          - a labs preview feature services.home-assistant.labsPreviewFeatures
            names that the deployed package does not register (the labs
            component prunes unknown keys from its store silently at the
            next start, so a typo would be a declaration that never
            applies and no error anywhere).

        The check holds every integration to the exact package pins of Home
        Assistant's manifests and skips an integration, and whatever depends on
        it, while one is unmet. The unit runs with --skip-pip and checks no
        pin, and nixpkgs ships some of the packages at another version
        (2026-12-12, Home Assistant 2026.12.1: nine, among them cronsim, where
        utility_meter asks for 2.8). The check below counts a requirement as
        met when the deployed package carries the package at any version and
        lists those pins in the report under "version_skew". A package that
        is missing altogether fails.

        Nothing is installed: Home Assistant's package installer is replaced
        by a stub, so the check can only see what the deployed package carries.

        The script actions are a second gate over the same configuration:
        Nix collects every service name a script action names
        (SCRIPT_ACTIONS), and each one that is not a template must be a
        service the deployed package has, or a declared script, or listed in
        ALLOWED_ACTIONS (a service registered at runtime, such as
        notify.<target>, which no file of the package describes).

        The dashboard feature types are a third gate: Nix collects every
        type the features lists of the dashboard's cards name
        (FEATURE_TYPES), and each one must be an entry of the feature
        registry of the deployed frontend (the home-assistant-frontend
        package this process imports, on the PYTHONPATH the unit runs with).

        Exit 1 on failure, 0 otherwise; a JSON report goes to stdout.
        """

        import importlib.util
        import json
        import logging
        import os
        import pathlib
        import re
        import sys
        from importlib import metadata
        from unittest.mock import patch

        from annotatedyaml import loader as yaml_loader
        from homeassistant import config as ha_config
        from homeassistant.helpers import config_validation as cv
        from homeassistant.scripts import check_config
        from homeassistant.util import package as pkg_util

        # PyYAML reads the services.yaml files of the deployed package. Home
        # Assistant itself depends on it, so its environment carries it; the
        # column-0 fallback in described_services is for the day that changes.
        try:
            import yaml
        except ImportError:
            yaml = None

        # The services of the script integration that every instance has,
        # whatever the configuration declares.
        SCRIPT_CORE_SERVICES = ("reload", "turn_off", "turn_on", "toggle")
        # A domain and a service are slugs (homeassistant.util.slugify): this
        # also keeps a name with a slash or a dot in its second half from
        # reaching the file system.
        SLUG = re.compile(r"[a-z0-9_]+")
        # The frontend's feature registry is found by the registry line of a
        # feature every frontend has. How far around that line an entry may
        # sit: the registry is about 1300 characters long today, and the
        # margin is for its growth.
        FEATURE_ANCHOR = "light-brightness"
        FEATURE_WINDOW = 3000

        # "Integration error: default_config - Requirements for recorder not found: ['SQLAlchemy==2.1.9']."
        REQUIREMENTS_MISSING = re.compile(
            r"^Integration error: [\w.]+ - Requirements for .+ not found: \[.*\]\.$"
        )

        log_records = []
        unmet_pins = {}


        class Collect(logging.Handler):
            """Keep every log record that reaches the root logger."""

            def emit(self, record):
                log_records.append((record.name, record.levelname, record.getMessage()))


        def deployed_version(requirement):
            """Version the deployed package carries for a requirement.

            None when the package is absent, or when the requirement is a URL
            that Home Assistant leaves to its package installer.
            """
            parsed = pkg_util.parse_requirement_safe(requirement)
            if parsed is None or parsed.url:
                return None
            try:
                return metadata.version(parsed.name)
            except metadata.PackageNotFoundError:
                return None


        def never_install(*args, **kwargs):
            """Stand-in for Home Assistant's pip installer inside a Nix build."""
            return False


        exact_pin_met = pkg_util.is_installed


        def present_at_any_version(requirement):
            """Stand-in for Home Assistant's exact-pin check: the package being there is enough."""
            version = deployed_version(requirement)
            if version is not None and not exact_pin_met(requirement):
                unmet_pins[requirement] = version
            return version is not None


        def named_components(config_dir):
            """The domains of the top-level keys of configuration.yaml."""
            config = ha_config.load_yaml_config_file(
                os.path.join(config_dir, "configuration.yaml"),
                yaml_loader.Secrets(pathlib.Path(config_dir)),
            )
            return sorted(cv.domain_key(key) for key in config)


        def load_config_flows(config_dir, domains):
            """Load each integration the way a config flow does when the owner adds it.

            homeassistant.config_entries._load_integration imports the component and
            then its config_flow platform; an ImportError there is the "Error occurred
            loading flow for integration" the UI shows as a failed add. Runs in the
            module path the unit gets: the PYTHONPATH the builder passes is the one the
            upstream module puts in the unit's Environment (the component packages
            reach the process that way, not through the hass launcher).
            """
            import asyncio  # noqa: PLC0415

            from homeassistant import core, loader  # noqa: PLC0415

            async def load():
                # The HomeAssistant object takes the running loop (same as the httpStore script).
                hass = core.HomeAssistant(config_dir)
                loader.async_setup(hass)
                hass.config.skip_pip = True
                failures = []
                for domain in domains:
                    try:
                        integration = await loader.async_get_integration(hass, domain)
                        if integration.config_flow:
                            await integration.async_get_platform("config_flow")
                        else:
                            await integration.async_get_component()
                    except Exception as error:  # noqa: BLE001
                        failures.append(f"{domain}: Home Assistant cannot load it: {error!r}")
                return failures

            return asyncio.run(load())


        def templates_on_integration_entities(config_dir):
            """configuration.yaml must not read integration_entities() in a template.

            Home Assistant re-renders a template when an entity the last render referenced
            changes, and integration_entities() references nothing: a sensor built on it
            renders once and never follows an integration added in the UI afterwards
            (2026-12-13, the plug of this deployment).
            """
            text = pathlib.Path(config_dir, "configuration.yaml").read_text()
            places = text.count("integration_entities(")
            if places:
                return [
                    f"gate: a template reads integration_entities() ({places} place):"
                    " it renders once and never follows an integration added in the UI"
                ]
            return []


        def described_services(services_yaml):
            """The top-level keys of a services.yaml that name a service.

            A key that starts with a dot names none: Home Assistant drops them
            before it reads the file (helpers/service.py, _SERVICES_SCHEMA);
            they carry anchors for the entries below them.
            """
            if yaml is None:
                # No YAML parser in this environment: a top-level key of a
                # services.yaml starts at column 0.
                names = re.findall(
                    r"^([a-z0-9_]+):", services_yaml.read_text(), re.MULTILINE
                )
            else:
                names = yaml.safe_load(services_yaml.read_text())
            return {str(name) for name in names or [] if not str(name).startswith(".")}


        def service_origin(domain, service, declared, cache):
            """Where the deployed package has a service, or None when it has it not.

            A component has a service when its services.yaml has a top-level key
            of that name or when it carries a file services/<service>.yaml (the
            split form). The script integration also answers to the four core
            services and to one service per script the configuration declares;
            the package describes the scripts of no configuration. The
            components are those of the package this script imports, the one
            being deployed.
            """
            if SLUG.fullmatch(domain) is None or SLUG.fullmatch(service) is None:
                return None
            if domain == "script":
                if service in SCRIPT_CORE_SERVICES:
                    return "script core service"
                if service in declared:
                    return "declared script"
            component = pathlib.Path(ha_config.__file__).parent / "components" / domain
            if not component.is_dir():
                return None
            if domain not in cache:
                services_file = component / "services.yaml"
                cache[domain] = described_services(services_file) if services_file.is_file() else set()
            if service in cache[domain]:
                return "services.yaml key"
            if (component / "services" / f"{service}.yaml").is_file():
                return "services/<service>.yaml"
            return None


        def check_actions(declared, actions, allowed):
            """Every service the script actions name, resolved against the deployed package.

            Returns the report entries and the failures. A template is not
            resolved: it names its service at call time. A name the owner
            lists in ALLOWED_ACTIONS is not resolved either: it is registered
            at runtime. Every other name is a service the deployed package has,
            or the gate fails with the script and the name.
            """
            cache = {}
            checked = []
            failures = []
            for entry in actions:
                script, name = entry["script"], entry["action"]
                domain, _, service = name.partition(".")
                if "{{" in name or "{%" in name:
                    origin, ok = "template", True
                elif name in allowed:
                    origin, ok = "allowed", True
                else:
                    try:
                        origin = service_origin(domain, service, declared, cache)
                    except Exception as error:  # noqa: BLE001
                        failures.append(
                            f"gate: could not read the services the package describes for {domain}: {error!r}"
                        )
                        origin, ok = "unreadable", False
                    else:
                        ok = origin is not None
                        if origin is None:
                            failures.append(
                                f"{script} -> {name}: not a service of Home Assistant "
                                f"(the package has no components/{domain}/services.yaml key "
                                f"or services/{service}.yaml)"
                            )
                checked.append({"script": script, "action": name, "ok": ok, "via": origin})
            return checked, failures


        def feature_entry(feature_type):
            """The line a feature type has in the frontend's feature registry, as a regex.

            The registry is a minified JS object that maps every feature type
            to a module export, the key quoted or not: "numeric-input":D.Q,
            toggle:W.N. The feature classes and the card editors name a type
            without the colon and the export, so the regex tells the registry
            line from those.
            """
            return re.compile(
                r"(^|[,{])[\"']?" + re.escape(feature_type) + r"[\"']?:[A-Za-z$_][\w$]*\.[\w$]+"
            )


        def feature_registry():
            """The feature registry of the deployed frontend, as the text to search.

            The frontend is the home-assistant-frontend package this process
            imports (hass_frontend): the builder passes the PYTHONPATH the
            unit runs with, and that path carries the package. Its
            frontend_latest directory holds the JS chunks the browser loads.
            A chunk that has the anchor's registry line holds a copy of the
            registry: the frontend is built more than once and each build
            carries its own.

            Returns the frontend as "home-assistant-frontend <version>" for
            the messages (None when the package is not importable), one
            (file name, windows) pair per copy, and a failure or None. With
            a failure there is no copy and nothing is resolved.
            """
            spec = importlib.util.find_spec("hass_frontend")
            if spec is None or spec.origin is None:
                return (
                    None,
                    [],
                    "gate: home-assistant-frontend is not on the path of this check,"
                    " so its feature registry cannot be read",
                )
            package = pathlib.Path(spec.origin).parent
            # The version from the package path (the directory named
            # home-assistant-frontend-<version> above site-packages).
            frontend = "home-assistant-frontend <version unknown>"
            for directory in (package, *package.parents):
                _, found, version = directory.name.partition("home-assistant-frontend-")
                if found:
                    frontend = f"home-assistant-frontend {version}"
                    break
            anchor = feature_entry(FEATURE_ANCHOR)
            copies = []
            try:
                for chunk in sorted((package / "frontend_latest").glob("*.js")):
                    text = chunk.read_text(errors="replace")
                    windows = [
                        text[max(0, hit.start() - FEATURE_WINDOW) : hit.end() + FEATURE_WINDOW]
                        for hit in anchor.finditer(text)
                    ]
                    if windows:
                        copies.append((chunk.name, windows))
            except OSError as error:
                return (
                    frontend,
                    [],
                    f"gate: could not read the chunks of the deployed frontend: {error!r}",
                )
            if not copies:
                return (
                    frontend,
                    [],
                    f'frontend feature registry not found (anchor "{FEATURE_ANCHOR}": 0 files)',
                )
            return frontend, copies, None


        def check_feature_types(frontend, copies, feature_types):
            """Every feature type the dashboard names, resolved against the frontend's registry.

            Returns the report entries and the failures. A type must have its
            registry line in every copy: the copies are built from one
            source, so a type missing from one is missing from the frontend.
            With no copy, or no frontend to read, every type fails.
            """
            files = sorted(name for name, _ in copies)
            checked = []
            failures = []
            for feature_type in feature_types:
                entry = feature_entry(feature_type)
                found = sorted(
                    name
                    for name, windows in copies
                    if any(entry.search(window) for window in windows)
                )
                ok = bool(files) and found == files
                checked.append(
                    {"type": feature_type, "ok": ok, "via": ", ".join(found) or None}
                )
                if not ok:
                    failures.append(
                        f'dashboard feature type "{feature_type}": not a card feature'
                        f" of the deployed frontend ({frontend})"
                    )
            return checked, failures


        def check_labs(features):
            """Every declared labs preview feature, resolved against the registry.

            Returns the report entries and the failures. A feature must
            sit in the labs registry of the deployed package
            (homeassistant/generated/labs.py): an unknown id would seed a
            store key the labs component prunes at the next start.
            """
            from homeassistant.generated.labs import LABS_PREVIEW_FEATURES

            checked = []
            failures = []
            for full_key in features:
                domain, _, feature = full_key.partition(".")
                known = feature in LABS_PREVIEW_FEATURES.get(domain, {})
                checked.append({"feature": full_key, "ok": known})
                if not known:
                    failures.append(
                        f'labs preview feature "{full_key}": '
                        "the deployed package has no such preview feature"
                    )
            return checked, failures


        def check_custom_cards(types, files):
            """Every custom card type a dashboard names must be defined by a registered resource.

            Only the browser loads the module of a custom card, at request time: a
            dashboard naming custom:<name> with no resource whose file defines that
            element shows "Custom element doesn't exist" and fails nothing at build
            time. Each type is resolved against the resource files this configuration
            registers (the unit links them under the config dir's www): the file must
            hold the element's definition, a call of customElements.define with the
            name as its first argument.
            """
            checked, failures = [], []
            for name in sorted(types):
                path = files.get(name)
                if path is None:
                    failures.append(
                        f'dashboard custom card type "{name}": '
                        "no Lovelace resource of this configuration provides it"
                    )
                    continue
                defined = re.compile(
                    "customElements\\s*\\.\\s*define\\s*\\(\\s*[\"']"
                    + re.escape(name)
                    + "[\"']\\s*,"
                )
                try:
                    text = pathlib.Path(path).read_text(encoding="utf-8", errors="replace")
                except OSError as error:
                    failures.append(
                        f'dashboard custom card type "{name}": '
                        f"its resource file cannot be read: {error!r}"
                    )
                    continue
                if not defined.search(text):
                    failures.append(
                        f'dashboard custom card type "{name}": {path} does not define it'
                    )
                    continue
                checked.append({"type": name, "file": path})
            return checked, failures


        def main(config_dir):
            try:
                named = named_components(config_dir)
            except Exception as error:  # noqa: BLE001
                named = []
                failures = [f"gate: could not read the top-level keys of configuration.yaml: {error!r}"]
            else:
                failures = []

            logging.getLogger().addHandler(Collect(level=logging.WARNING))
            with (
                patch.object(pkg_util, "install_package", never_install),
                patch.object(pkg_util, "is_installed", present_at_any_version),
            ):
                result = check_config.check(config_dir)

            failures.extend(
                load_config_flows(config_dir, json.loads(os.environ["PROMISED_COMPONENTS"]))
            )
            failures.extend(templates_on_integration_entities(config_dir))
            collected = json.loads(pathlib.Path(os.environ["SCRIPT_ACTIONS"]).read_text())
            checked, action_failures = check_actions(
                collected["scripts"], collected["actions"], json.loads(os.environ["ALLOWED_ACTIONS"])
            )
            failures.extend(action_failures)
            declared = json.loads(pathlib.Path(os.environ["FEATURE_TYPES"]).read_text())
            if not (isinstance(declared, list) and all(isinstance(name, str) for name in declared)):
                failures.append("gate: FEATURE_TYPES is not a JSON list of feature type names")
                declared = []
            frontend, copies, registry_failure = feature_registry()
            if registry_failure:
                failures.append(registry_failure)
            features_checked, feature_failures = check_feature_types(frontend, copies, declared)
            failures.extend(feature_failures)
            declared_labs = json.loads(os.environ["LABS_FEATURES"])
            if not (
                isinstance(declared_labs, list)
                and all(isinstance(name, str) for name in declared_labs)
            ):
                failures.append("gate: LABS_FEATURES is not a JSON list of labs feature ids")
                declared_labs = []
            labs_checked, labs_failures = check_labs(declared_labs)
            failures.extend(labs_failures)
            declared_cards = json.loads(pathlib.Path(os.environ["CUSTOM_CARDS"]).read_text())
            if not (
                isinstance(declared_cards, dict)
                and isinstance(declared_cards.get("types"), list)
                and isinstance(declared_cards.get("files"), dict)
            ):
                failures.append("gate: CUSTOM_CARDS is not a JSON object of types and files")
                declared_cards = {"types": [], "files": {}}
            cards_checked, card_failures = check_custom_cards(
                declared_cards["types"], declared_cards["files"]
            )
            failures.extend(card_failures)

            reported = set()
            for failures_by_domain in (result["except"], result["warn"]):
                for domain, messages in failures_by_domain.items():
                    reported.add(domain)
                    for message in messages:
                        missing = REQUIREMENTS_MISSING.match(str(message))
                        note = " (not in the deployed package at any version)" if missing else ""
                        failures.append(f"{domain}: {message}{note}")
            failures.extend(
                f"{logger} ({level}): {message}"
                for logger, level, message in log_records
                if logging.getLevelName(level) >= logging.ERROR
            )
            # The silent case: the check skipped a component and said so
            # nowhere under its own name.
            validated = result["components"].keys()
            failures.extend(
                f"{domain}: configuration.yaml names this component "
                "and the config check did not validate it"
                for domain in named
                if domain not in validated and domain not in reported
            )
            print(
                json.dumps(
                    {
                        "components": sorted(validated),
                        "config_flows": sorted(json.loads(os.environ["PROMISED_COMPONENTS"])),
                        "version_skew": sorted(
                            (
                                {"requirement": requirement, "deployed": version}
                                for requirement, version in unmet_pins.items()
                            ),
                            key=lambda entry: entry["requirement"],
                        ),
                        "log_warnings": sorted(
                            {"logger": logger, "message": message}
                            for logger, level, message in log_records
                            if logging.getLevelName(level) == logging.WARNING
                        ),
                        "actions": checked,
                        "feature_types": features_checked,
                        "labs_features": labs_checked,
                        "custom_cards": cards_checked,
                        "feature_registry": {
                            "frontend": frontend,
                            "chunks": sorted(name for name, _ in copies),
                        },
                        "failures": failures,
                    },
                    indent=2,
                    default=str,
                )
            )
            print(
                f"actions checked: {len(checked)} (templated: "
                f"{sum(entry['via'] == 'template' for entry in checked)}, allowed: "
                f"{sum(entry['via'] == 'allowed' for entry in checked)}), "
                f"feature types checked: {len(features_checked)} "
                f"(frontend: {frontend}, registry chunks: {len(copies)}), "
                f"labs features checked: {len(labs_checked)} "
                f"({sum(entry['ok'] for entry in labs_checked)} known), "
                f"custom cards checked: {len(cards_checked)}",
                file=sys.stderr,
            )
            return 1 if failures else 0


        if __name__ == "__main__":
            sys.exit(main(sys.argv[1]))
      '';
      pythonWithHa = cfg.finalPackage.python3Packages.python.withPackages (ps: [ ps.homeassistant ]);
      configCheck =
        pkgs.runCommand "home-assistant-config-check"
          {
            # The file the unit really starts from, not a second render.
            passedConfigFile = config.environment.etc."home-assistant/configuration.yaml".source;
            # The integrations the owner adds in the UI; configuration.yaml never names them.
            # The custom components are among them by the domains their package
            # directories carry: flightradar24 has no YAML key, and the owner
            # adds it in the interface.
            promisedComponents = builtins.toJSON (cfg.extraComponents ++ customComponentDomains);
            # The custom card types the dashboards name and the resource files
            # that should define them, for the gate's check of the dashboards.
            customCards = pkgs.writeText "home-assistant-custom-cards.json" (
              builtins.toJSON {
                types = customCardTypes;
                files = customCardFiles;
              }
            );
            # The services the script actions name and the scripts the
            # configuration declares, for the gate's second check.
            scriptActions = pkgs.writeText "home-assistant-script-actions.json" (builtins.toJSON scriptActions);
            # The feature types the dashboard's features lists name, for the
            # gate's third check.
            featureTypes = pkgs.writeText "home-assistant-dashboard-feature-types.json" (
              builtins.toJSON dashboardFeatureTypes
            );
            # The services the gate must not resolve (registered at runtime).
            allowedActions = builtins.toJSON cfg.configCheckAllowActions;
            # The labs preview features the unit turns on, for the gate's
            # check against the deployed package's labs registry.
            labsFeatures = builtins.toJSON cfg.labsPreviewFeatures;
            # Linked as the unit links them at start: the check must find a
            # custom component to validate its YAML key.
            inherit customComponentsDir;
          }
          ''
            set -eu
            export HOME=$TMPDIR
            export PROMISED_COMPONENTS="$promisedComponents"
            export CUSTOM_CARDS="$customCards"
            export SCRIPT_ACTIONS="$scriptActions"
            export FEATURE_TYPES="$featureTypes"
            export ALLOWED_ACTIONS="$allowedActions"
            export LABS_FEATURES="$labsFeatures"
            mkdir config
            cp "$passedConfigFile" config/configuration.yaml
            ln -s "$customComponentsDir" config/custom_components
            status=0
            PYTHONPATH=${cfg.finalPackage.pythonPath} \
              ${pythonWithHa}/bin/python ${configCheckScript} "$PWD/config" > result.json || status=$?
            if [ "$status" -ne 0 ]; then
              echo "home-assistant: configuration.yaml failed Home Assistant's config check" >&2
              cat result.json >&2
              exit 1
            fi
            cat result.json
            # The report is the output too, so it can be read without the
            # build log.
            mkdir "$out"
            cp result.json "$out/result.json"
          '';

      # The HTTP settings in Home Assistant's own store format, rendered by
      # Home Assistant's own store code at the version being deployed: a
      # change of that format upstream fails this build, not the first start.
      httpStore =
        pkgs.runCommand "home-assistant-http-store"
          {
            script = pkgs.writeText "home-assistant-http-store.py" ''
              """Render Home Assistant's HTTP settings store from a YAML-shaped config.

              The two steps the http component runs for an http: block
              (validate into the pending slot, then promote to stable), so the
              output is what an admin's confirmation leaves in .storage/http.

              Usage: python home-assistant-http-store.py <scratch config dir> <config.json>
              """

              import asyncio
              import json
              import sys
              from pathlib import Path

              from homeassistant.components.http import config as http_config
              from homeassistant.core import HomeAssistant


              async def render(config_dir, yaml_config):
                  hass = HomeAssistant(config_dir)
                  store = http_config.HTTPConfigStore(hass)
                  await store.async_load()
                  await store.async_migrate_yaml(yaml_config)
                  await store.async_promote_pending()


              config_dir = sys.argv[1]
              yaml_config = json.loads(Path(sys.argv[2]).read_text())
              asyncio.run(render(config_dir, yaml_config))
              document = json.loads(Path(config_dir, ".storage", "http").read_text())
              # A fixed timestamp keeps the output the same for the same input.
              document["data"]["stable"]["created_at"] = "1970-01-01T00:00:00+00:00"
              print(json.dumps(document, indent=2))
            '';
            httpConfigJson = pkgs.writeText "home-assistant-http-config.json" (builtins.toJSON httpConfig);
          }
          ''
            set -eu
            export HOME=$TMPDIR
            mkdir config
            PYTHONPATH=${cfg.finalPackage.pythonPath} \
              ${pythonWithHa}/bin/python "$script" "$PWD/config" "$httpConfigJson" > $out
          '';

      loopback = [
        "127.0.0.1"
        "::1"
      ];

      # The home location, written into Home Assistant's own core config
      # store before every start. The coordinates are sops secrets because
      # this repository is public and configuration.yaml lands world-readable
      # in the store: the only plaintext copies are /run/secrets and
      # /var/lib/hass, both the service user's.
      locationScript = pkgs.writeText "home-assistant-location.py" ''
        """Set the home location in Home Assistant's core config store.

        Usage: python home-assistant-location.py <config dir> <latitude file> <longitude file> <elevation file>

        The three files hold one number each (sops secrets). The store file
        is read, the three values are replaced, everything else in it stays.
        A value that is missing or not a number leaves the store untouched.
        Nothing prints the values.
        """

        import json
        import math
        import os
        import sys
        from pathlib import Path

        STORE_KEY = "core.config"
        KEYS = ("latitude", "longitude", "elevation")
        LIMITS = ((-90.0, 90.0), (-180.0, 180.0), (None, None))


        def read_number(path, low, high):
            try:
                value = float(Path(path).read_text().strip())
            except (OSError, ValueError):
                return None
            if not math.isfinite(value):
                return None
            if (low is not None and value < low) or (high is not None and value > high):
                return None
            return value


        def main():
            config_dir, *value_files = sys.argv[1:]
            values = [
                read_number(path, low, high)
                for path, (low, high) in zip(value_files, LIMITS, strict=True)
            ]
            if None in values:
                print(
                    "home-assistant: location not set: a coordinate secret is missing, "
                    "a placeholder or out of range; the location in Home Assistant stays as it is",
                    file=sys.stderr,
                )
                return 0
            # Home Assistant keeps the elevation as a whole number of metres.
            values[2] = int(values[2])

            storage = Path(config_dir, ".storage")
            store = storage / STORE_KEY
            document = {"version": 1, "minor_version": 3, "key": STORE_KEY, "data": {}}
            if store.exists():
                try:
                    existing = json.loads(store.read_text())
                    data = existing["data"]
                except (ValueError, KeyError, TypeError) as error:
                    print(
                        f"home-assistant: {store} is not a core config store Home Assistant "
                        f"can read ({error!r}); nothing was changed",
                        file=sys.stderr,
                    )
                    return 1
                document = {**existing, "key": STORE_KEY, "data": data}
            if all(document["data"].get(key) == value for key, value in zip(KEYS, values, strict=True)):
                return 0

            document["data"].update(dict(zip(KEYS, values, strict=True)))
            storage.mkdir(parents=True, exist_ok=True)
            temporary = storage / f"{STORE_KEY}.tmp"
            temporary.write_text(json.dumps(document, indent=2) + "\n")
            os.chmod(temporary, 0o600)
            os.replace(temporary, store)
            print(
                "home-assistant: home location written to the core config store from the sops secrets",
                file=sys.stderr,
            )
            return 0


        if __name__ == "__main__":
            sys.exit(main())
      '';

      # The GPS zones, written into Home Assistant's own zone store
      # before every start. The zones are one sops secret (a JSON array)
      # because this repository is public: a zone names a place on the
      # map the owner goes to. Nix adds and updates by id; a zone the
      # owner made in Home Assistant that Nix does not declare stays.
      zonesScript = pkgs.writeText "home-assistant-zones.py" ''
        """Set the GPS zones in Home Assistant's zone store.

        Usage: python home-assistant-zones.py <config dir> <zones secret file>

        The secret file holds one JSON array of zones. Every zone carries
        an id (a Home Assistant slug), a name, a latitude and a longitude,
        and may carry a radius (default 100), an icon and passive (default
        false). The store file is read, the declared zones are added or
        replaced by id, everything else in it stays. The file is written
        only when something changed. A secret that is missing or not a
        valid zones array leaves the store untouched. Nothing prints the
        coordinates.
        """

        import json
        import math
        import os
        import re
        import sys
        from pathlib import Path

        STORE_KEY = "zone"
        ID_PATTERN = re.compile(r"[a-z0-9]+(_[a-z0-9]+)*")


        def read_zones(path):
            try:
                zones = json.loads(Path(path).read_text().strip())
            except (OSError, ValueError):
                return None
            if not isinstance(zones, list):
                return None
            prepared = []
            for zone in zones:
                if not isinstance(zone, dict):
                    return None
                zone_id = zone.get("id")
                name = zone.get("name")
                latitude = zone.get("latitude")
                longitude = zone.get("longitude")
                radius = zone.get("radius", 100.0)
                icon = zone.get("icon")
                passive = zone.get("passive", False)
                if not isinstance(zone_id, str) or not ID_PATTERN.fullmatch(zone_id):
                    return None
                if not isinstance(name, str) or not name:
                    return None
                for value in (latitude, longitude):
                    if (
                        not isinstance(value, (int, float))
                        or isinstance(value, bool)
                        or not math.isfinite(value)
                    ):
                        return None
                if not -90.0 <= latitude <= 90.0 or not -180.0 <= longitude <= 180.0:
                    return None
                if (
                    not isinstance(radius, (int, float))
                    or isinstance(radius, bool)
                    or not math.isfinite(radius)
                    or radius < 0
                ):
                    return None
                if icon is not None and not isinstance(icon, str):
                    return None
                if not isinstance(passive, bool):
                    return None
                prepared.append(
                    {
                        "id": zone_id,
                        "name": name,
                        "latitude": latitude,
                        "longitude": longitude,
                        "radius": float(radius),
                        "icon": icon,
                        "passive": passive,
                    }
                )
            return prepared


        def main():
            config_dir, secret = sys.argv[1:]
            zones = read_zones(secret)
            if zones is None:
                print(
                    "home-assistant: zones not set: the zones secret is missing, "
                    "a placeholder or not a valid zones array; the zones in "
                    "Home Assistant stay as they are",
                    file=sys.stderr,
                )
                return 0

            storage = Path(config_dir, ".storage")
            store = storage / STORE_KEY
            document = {
                "version": 1,
                "minor_version": 1,
                "key": STORE_KEY,
                "data": {"items": []},
            }
            if store.exists():
                try:
                    existing = json.loads(store.read_text())
                    data = existing["data"]
                    if not isinstance(data, dict) or not isinstance(data.get("items"), list):
                        raise ValueError("data.items is not a list")
                except (ValueError, KeyError, TypeError) as error:
                    print(
                        f"home-assistant: {store} is not a zone store Home Assistant "
                        f"can read ({error!r}); nothing was changed",
                        file=sys.stderr,
                    )
                    return 1
                document = {**existing, "key": STORE_KEY, "data": data}

            declared = {zone["id"]: zone for zone in zones}
            merged = []
            placed = set()
            for item in document["data"]["items"]:
                item_id = item.get("id") if isinstance(item, dict) else None
                if item_id in declared:
                    merged.append(declared[item_id])
                    placed.add(item_id)
                else:
                    merged.append(item)
            for zone_id, zone in declared.items():
                if zone_id not in placed:
                    merged.append(zone)

            if merged == document["data"]["items"]:
                return 0

            document["data"]["items"] = merged
            storage.mkdir(parents=True, exist_ok=True)
            temporary = storage / f"{STORE_KEY}.tmp"
            temporary.write_text(json.dumps(document, indent=2) + "\n")
            os.chmod(temporary, 0o600)
            os.replace(temporary, store)
            print(
                "home-assistant: GPS zones written to the zone store from the sops secret",
                file=sys.stderr,
            )
            return 0


        if __name__ == "__main__":
            sys.exit(main())
      '';

      # The labs preview features, merged into Home Assistant's own
      # core.labs store before every start. There is no YAML option: the
      # store file is read, the declared features are added to
      # preview_feature_status, and everything already in the file stays
      # (the owner's own toggles, such as frontend.winter_mode, live
      # there too). A store that is not a core.labs store fails the step
      # and changes nothing; Home Assistant moves such a file aside
      # itself and starts empty.
      labsScript =
        let
          features = builtins.toJSON cfg.labsPreviewFeatures;
        in
        pkgs.writeText "home-assistant-labs.py" ''
          """Merge the Nix-declared labs preview features into the core.labs store.

          Usage: python home-assistant-labs.py <config dir>

          The store file is read, the features are added to
          preview_feature_status (deduplicated, sorted), and everything
          already in the file stays. The file is written only when
          something changed. Nix adds; it never removes: a feature
          dropped from the list stays on until it is toggled off in
          Home Assistant's interface.
          """

          import json
          import os
          import sys
          from pathlib import Path

          STORE_KEY = "core.labs"
          FEATURES = ${features}


          def main():
              if not FEATURES:
                  return 0
              store = Path(sys.argv[1], ".storage", STORE_KEY)
              status = []
              if store.exists():
                  try:
                      data = json.loads(store.read_text())["data"]["preview_feature_status"]
                      for item in data:
                          status.append((item["domain"], item["preview_feature"]))
                  except (ValueError, KeyError, TypeError) as error:
                      print(
                          f"home-assistant: {store} is not a core.labs store Home Assistant "
                          f"can read ({error!r}); nothing was changed",
                          file=sys.stderr,
                      )
                      return 1
              desired = sorted(set(status) | {tuple(f.split(".", 1)) for f in FEATURES})
              if desired == sorted(status):
                  return 0
              document = {
                  "version": 1,
                  "minor_version": 1,
                  "key": STORE_KEY,
                  "data": {
                      "preview_feature_status": [
                          {"domain": domain, "preview_feature": feature}
                          for domain, feature in desired
                      ]
                  },
              }
              store.parent.mkdir(parents=True, exist_ok=True)
              temporary = store.parent / (STORE_KEY + ".tmp")
              temporary.write_text(json.dumps(document, indent=2) + "\n")
              os.chmod(temporary, 0o600)
              os.replace(temporary, store)
              print(
                  "home-assistant: labs preview features applied from Nix: "
                  + ", ".join(FEATURES),
                  file=sys.stderr,
              )
              return 0


          if __name__ == "__main__":
            sys.exit(main())
        '';

      # The dashboard resources Nix registers (lovelaceResources), merged into
      # Home Assistant's lovelace_resources store before every start. The
      # instance runs in storage mode, Home Assistant's default, where that
      # file is the list the frontend loads. A resource is known by the path
      # of its URL: one the store already has is updated where it sits, one
      # it lacks is appended, and everything else in the file stays (the
      # Flightradar24 integration and the Marketplace write it too). Nix adds
      # and updates; it never removes.
      resourcesScript =
        let
          resources = builtins.toJSON (map (resource: { inherit (resource) id url type; }) lovelaceResources);
        in
        pkgs.writeText "home-assistant-resources.py" ''
          """Merge the Nix-declared dashboard resources into the Lovelace resource store.

          Usage: python home-assistant-resources.py <config dir>

          Home Assistant keeps its dashboard resources in .storage/lovelace_resources
          when it runs in storage mode (its default, and the mode of this instance:
          the Flightradar24 integration and the Marketplace write that file too). The
          file is read and each declared resource is matched by the path of its URL:
          one the store already has is updated where it sits (its id and its place
          stay, the URL carries the version), one it lacks is appended. Everything
          else in the file stays. The file is written only when something changed.
          Nix adds and updates; it never removes.
          """

          import json
          import os
          import sys
          from pathlib import Path

          STORE_KEY = "lovelace_resources"
          RESOURCES = ${resources}


          def path_of(url):
              """The URL without its query: what a resource is known by."""
              return str(url).split("?", 1)[0]


          def main():
              store = Path(sys.argv[1], ".storage", STORE_KEY)
              document = {
                  "version": 1,
                  "minor_version": 1,
                  "key": STORE_KEY,
                  "data": {"items": []},
              }
              if store.exists():
                  try:
                      document = json.loads(store.read_text())
                      for item in document["data"]["items"]:
                          # The shape of an entry, the way Home Assistant writes it.
                          str(item["id"])
                          path_of(item["url"])
                          str(item["type"])
                  except (ValueError, KeyError, TypeError) as error:
                      print(
                          f"home-assistant: {store} is not a resource store Home Assistant "
                          f"can read ({error!r}); nothing was changed",
                          file=sys.stderr,
                      )
                      return 1
              merged = [dict(item) for item in document["data"]["items"]]
              changed = False
              for resource in RESOURCES:
                  declared = {
                      "id": resource["id"],
                      "url": resource["url"],
                      "type": resource["type"],
                  }
                  existing = [
                      item for item in merged if path_of(item["url"]) == path_of(declared["url"])
                  ]
                  if existing:
                      first = existing[0]
                      if first["url"] != declared["url"] or first["type"] != declared["type"]:
                          first["url"] = declared["url"]
                          first["type"] = declared["type"]
                          changed = True
                  else:
                      merged.append(declared)
                      changed = True
              if not changed:
                  return 0
              document["data"]["items"] = merged
              store.parent.mkdir(parents=True, exist_ok=True)
              temporary = store.parent / (STORE_KEY + ".tmp")
              temporary.write_text(json.dumps(document, indent=2) + "\n")
              os.chmod(temporary, 0o600)
              os.replace(temporary, store)
              print(
                  "home-assistant: dashboard resources applied from Nix: "
                  + ", ".join(resource["url"] for resource in RESOURCES),
                  file=sys.stderr,
              )
              return 0


          if __name__ == "__main__":
            sys.exit(main())
        '';

      # The Overview (services.home-assistant.overview): what Home Assistant's
      # own home panel shows (/home/overview, the page the instance opens
      # on). The panel takes neither YAML nor a dashboard config; the
      # frontend of 2026.12 (tag 20261125.5, src/data/frontend.ts and
      # home_shortcuts.ts) reads two stores, and the unit merges the
      # declared data into each before every start:
      #   - frontend.system_data, key "home": favorite_entities (the tiles
      #     under Favorites, in order) and shortcuts (the cards under
      #     Summaries, in order: the summaries the frontend offers and the
      #     custom ones, which open a path). With no favorites stored the
      #     panel guesses them (this instance showed "Body height").
      #   - core.entity_registry: the name and icon of a tile's entity. A
      #     tile is 178 px wide on a desktop and shows the name on one
      #     line, so a name past about 14 characters is cut ("Monitor
      #     hours showing today"); the panel renders its cards itself, so
      #     the registry is the only place a tile can be named. An entity
      #     that belongs to a device is named by it (the interface shows
      #     "NestAudio6203 Speaker"), which no registry name changes.
      # Nix adds and sets, it never removes: a declared tile or shortcut
      # removed in the interface comes back with the next start, a tile or
      # shortcut added there stays after the declared ones, and a name
      # changed there is the declared one again after the next start. To
      # change any of it, change it here.
      # `or false`: the health module is not imported on every host.
      healthEnabled = config.services.home-assistant.health.enable or false;
      # The browser remote of the television (the module
      # home-assistant-television-browser) is not imported on every host
      # either.
      browserEnabled = config.services.home-assistant.television-browser.enable or false;
      # The sleep module (the bedtime and the wake-up read from the phone)
      # is not imported on every host either. Its switch is read by its own
      # name: a flag that reads another name is false, and the Overview loses
      # the tile, the label and the shortcut without one word (2026-12-18 to
      # 2026-12-23). The assertion at the end of the module fails on that,
      # and a renamed option set is an evaluation error the first time it is read.
      sleepEnabled = config.services.home-assistant.sleep.enable or false;
      sleepCfg = config.services.home-assistant.sleep;
      overviewTiles = [
        "sensor.metered_plug_power"
        "sensor.metered_plug_cost_today"
        "sensor.metered_plug_cost_this_month"
      ]
      ++ lib.optionals cfg.displays.enable [
        "sensor.monitor_state"
        "sensor.monitor_hours_showing_today"
        # The television's turn-on (scriptConfig): a tile that runs it.
        "script.turn_on_television"
      ]
      ++ lib.optionals healthEnabled [
        "sensor.body_weight"
        "sensor.body_mass_index"
        "sensor.weight_change_in_7_days"
        "sensor.steps"
      ]
      ++ lib.optionals speech.enable [
        speakerEntity
        "script.announce"
      ]
      ++ lib.optionals sleepEnabled [ sleepCfg.stateEntity ];
      overviewLabels = {
        "sensor.metered_plug_power".name = "Metered power";
        "sensor.metered_plug_cost_today" = {
          name = "Cost today";
          icon = "mdi:cash";
        };
        "sensor.metered_plug_cost_this_month" = {
          name = "Cost this month";
          icon = "mdi:cash";
        };
      }
      // lib.optionalAttrs cfg.displays.enable {
        "sensor.monitor_hours_showing_today".name = "Monitor on today";
        "script.turn_on_television".name = "Turn on TV";
      }
      // lib.optionalAttrs healthEnabled {
        "sensor.body_weight".name = "Weight";
        "sensor.body_mass_index".name = "BMI";
        "sensor.weight_change_in_7_days".name = "Weight, 7 days";
      }
      // lib.optionalAttrs speech.enable {
        "script.announce".name = "Announce";
      }
      // lib.optionalAttrs sleepEnabled {
        ${sleepCfg.stateEntity}.name = "Sleep";
      };
      overviewShortcuts = [
        {
          path = "/energy-cost";
          label = "Energy cost";
          icon = "mdi:cash";
          color = "amber";
        }
      ]
      ++ lib.optionals cfg.airspace.enable [
        {
          path = "/airspace-3d";
          label = "Airspace";
          icon = "mdi:airplane";
          color = "cyan";
        }
      ]
      ++ lib.optionals healthEnabled [
        {
          path = "/health-overview";
          label = "Health";
          icon = "mdi:heart-pulse";
          color = "red";
        }
      ]
      ++ lib.optionals browserEnabled [
        {
          path = "/tv-browser";
          label = "TV browser";
          icon = "mdi:web";
          color = "teal";
        }
      ]
      ++ lib.optionals speech.enable [
        {
          path = "/energy-cost/speaker";
          label = "Speaker";
          icon = "mdi:speaker-message";
          color = "blue";
        }
      ]
      ++ lib.optionals sleepEnabled [
        {
          path = sleepCfg.dashboardPath;
          label = "Sleep";
          icon = "mdi:bed";
          color = "purple";
        }
      ];
      overviewScript =
        let
          favorites = builtins.toJSON cfg.overview.favorites;
          shortcuts = builtins.toJSON (
            map (
              shortcut: { type = "custom"; } // (lib.filterAttrs (_: value: value != null) shortcut)
            ) cfg.overview.shortcuts
          );
        in
        pkgs.writeText "home-assistant-overview.py" ''
          """Merge the Nix-declared Overview into Home Assistant's frontend settings store.

          Usage: python home-assistant-overview.py <config dir>

          The store frontend.system_data holds the frontend's own settings
          under one key each; the Overview (the generated "home" panel)
          reads its key "home": favorite_entities (the tiles under
          Favorites, in order) and shortcuts (the cards under Summaries, in
          order). The declared tiles come first, then whatever the owner
          added in the interface. A declared shortcut, known by its path,
          carries the declared label, icon and color where it sits, and one
          the store does not have is appended; the owner's other shortcuts
          and every summary stay as they are. The file is written only when
          something changed. Nix adds and never removes: a declared tile
          or shortcut removed in the interface comes back with the next
          start.
          """

          import json
          import os
          import sys
          from pathlib import Path

          STORE_KEY = "frontend.system_data"
          FAVORITES = ${favorites}
          SHORTCUTS = ${shortcuts}


          def merge_favorites(stored):
              if not isinstance(stored, list) or not all(isinstance(item, str) for item in stored):
                  raise TypeError("favorite_entities is not a list of entity ids")
              return FAVORITES + [item for item in stored if item not in FAVORITES]


          def merge_shortcuts(stored):
              if not isinstance(stored, list) or not all(isinstance(item, dict) for item in stored):
                  raise TypeError("shortcuts is not a list of shortcuts")
              pending = {item["path"]: item for item in SHORTCUTS}
              placed = set()
              merged = []
              for item in stored:
                  path = item.get("path") if item.get("type") == "custom" else None
                  if path in pending:
                      if path not in placed:
                          merged.append(pending[path])
                          placed.add(path)
                  else:
                      merged.append(item)
              merged += [item for path, item in pending.items() if path not in placed]
              return merged


          def main():
              store = Path(sys.argv[1], ".storage", STORE_KEY)
              envelope = {"version": 1, "minor_version": 1, "key": STORE_KEY, "data": {}}
              try:
                  document = json.loads(store.read_text()) if store.exists() else dict(envelope)
                  data = document["data"]
                  home = data["home"] if "home" in data else {}
                  if not isinstance(data, dict) or not isinstance(home, dict):
                      raise TypeError("home is not an object")
                  before = dict(home)
                  home["favorite_entities"] = merge_favorites(home.get("favorite_entities", []))
                  home["shortcuts"] = merge_shortcuts(home.get("shortcuts", []))
              except (ValueError, KeyError, TypeError) as error:
                  print(
                      f"home-assistant: {store} is not a frontend settings store Home Assistant "
                      f"can read ({error!r}); nothing was changed",
                      file=sys.stderr,
                  )
                  return 1
              if home == before:
                  return 0
              data["home"] = home
              store.parent.mkdir(parents=True, exist_ok=True)
              temporary = store.parent / (STORE_KEY + ".tmp")
              temporary.write_text(json.dumps(document, indent=2) + "\n")
              os.chmod(temporary, 0o600)
              os.replace(temporary, store)
              print(
                  "home-assistant: Overview applied from Nix: "
                  f"{len(home['favorite_entities'])} tiles, {len(home['shortcuts'])} shortcuts",
                  file=sys.stderr,
              )
              return 0


          if __name__ == "__main__":
              sys.exit(main())
        '';
      overviewLabelsScript =
        let
          labels = builtins.toJSON cfg.overview.labels;
        in
        pkgs.writeText "home-assistant-overview-labels.py" ''
          """Set the Nix-declared Overview labels in Home Assistant's entity registry.

          Usage: python home-assistant-overview-labels.py <config dir>

          The registry (core.entity_registry) holds the name and icon an
          entity shows in the interface. Every declared label is set on its
          entity; a name or icon that is null is not declared and leaves
          what the registry has. An entity the registry does not have yet
          is skipped and named in the journal: a rebuilt instance
          registers its entities during its first run, so they get their
          labels at the next start. An entity that belongs to a device is
          skipped too: the interface shows its name behind the device's,
          which no registry name changes. The file is written only when
          something changed. Nix sets and never clears: a name changed in
          the interface is the declared one again after the next start.
          """

          import json
          import os
          import sys
          from pathlib import Path

          STORE_KEY = "core.entity_registry"
          # Parsed, not written as a literal: a label's null is JSON and not Python.
          LABELS = json.loads(
              """
          ${labels}
              """
          )


          def main():
              store = Path(sys.argv[1], ".storage", STORE_KEY)
              if not store.exists():
                  print(
                      "home-assistant: no entity registry yet, so no Overview label was applied;"
                      " they apply at the next start",
                      file=sys.stderr,
                  )
                  return 0
              try:
                  document = json.loads(store.read_text())
                  entities = document["data"]["entities"]
                  if not isinstance(entities, list) or not all(
                      isinstance(entry, dict) and isinstance(entry.get("entity_id"), str)
                      for entry in entities
                  ):
                      raise TypeError("data.entities is not a list of registry entries")
              except (ValueError, KeyError, TypeError) as error:
                  print(
                      f"home-assistant: {store} is not an entity registry Home Assistant "
                      f"can read ({error!r}); nothing was changed",
                      file=sys.stderr,
                  )
                  return 1
              changed = []
              device_named = []
              registered = set()
              for entry in entities:
                  registered.add(entry["entity_id"])
                  label = LABELS.get(entry["entity_id"])
                  if label is None:
                      continue
                  if entry.get("has_entity_name") and entry.get("device_id"):
                      device_named.append(entry["entity_id"])
                      continue
                  for field in ("name", "icon"):
                      if label.get(field) is not None and entry.get(field) != label[field]:
                          entry[field] = label[field]
                          if entry["entity_id"] not in changed:
                              changed.append(entry["entity_id"])
              missing = [entity_id for entity_id in LABELS if entity_id not in registered]
              for reason, entity_ids in (
                  ("an entity not registered yet", missing),
                  ("an entity named by its device", device_named),
              ):
                  if entity_ids:
                      print(
                          "home-assistant: Overview label not applied to "
                          f"{reason}: {', '.join(entity_ids)}",
                          file=sys.stderr,
                      )
              if not changed:
                  return 0
              store.parent.mkdir(parents=True, exist_ok=True)
              temporary = store.parent / (STORE_KEY + ".tmp")
              temporary.write_text(json.dumps(document, indent=2) + "\n")
              os.chmod(temporary, 0o600)
              os.replace(temporary, store)
              print(
                  "home-assistant: Overview labels applied from Nix: " + ", ".join(changed),
                  file=sys.stderr,
              )
              return 0


          if __name__ == "__main__":
              sys.exit(main())
        '';

      # Home Assistant's own Energy dashboard (/energy), seeded from Nix at
      # the first start like the HTTP settings store. With no preferences
      # the energy integration is unconfigured (its websocket API answers
      # "No prefs") and writes none until an admin saves its dialog, and the
      # Overview shows its "Today's energy" summary only for a configured
      # grid source. The document is the storage envelope as the component
      # writes it (homeassistant/components/energy/data.py,
      # _EnergyPreferencesStore: version 1, minor version 5 on 2026.12.1)
      # with the grid source in the shape the dialog saves; the component
      # migrates an older minor version at load, as it does for every
      # instance's stored file. The dashboard prices nothing on purpose:
      # the price helper stays the single price source, and the Energy cost
      # dashboard is where the PLN figures live.
      energyStore = pkgs.writeText "home-assistant-energy-store.json" (
        builtins.toJSON {
          version = 1;
          minor_version = 5;
          key = "energy";
          data = {
            energy_sources = [
              {
                type = "grid";
                stat_energy_from = "sensor.metered_plug_energy";
                stat_energy_to = null;
                stat_cost = null;
                entity_energy_price = null;
                number_energy_price = null;
                stat_compensation = null;
                entity_energy_price_export = null;
                number_energy_price_export = null;
              }
            ];
            device_consumption = [ ];
            device_consumption_water = [ ];
            device_consumption_gas = [ ];
          };
        }
      );
    in
    {
      # Platform-truth catalog entry (ADR-008): unconditional — describes
      # what EXISTS platform-wide. Hosts/VMs importing this module MUST
      # co-import nixosModules.catalog (loud eval failure otherwise).
      imports = [
        {
          services.catalog.home-assistant = {
            subdomain = "hass";
            port = ports.home-assistant;
            description = "Home Assistant: meters the display behind the Shelly Plug M Gen3 and prices its energy (hass.<domain>)";
            healthPath = "/manifest.json";
          };
        }
      ];

      options.services.home-assistant.energyPrice = lib.mkOption {
        type = lib.types.addCheck lib.types.float (price: price >= 0);
        default = 1.10;
        description = ''
          Price of one kWh in PLN: the number the "metered plug cost"
          sensors multiply energy with. It is the initial value of the
          input_number.electricity_price helper, which the owner edits in
          the UI. The default is the owner's figure (2026-12-11): the top of
          the range of variable all-in prices of a Polish household tariff in
          2026 (energy plus distribution and per-kWh fees; 0.97-1.10 by
          operator, URE-approved 2026 tariffs).
        '';
      };

      options.services.home-assistant.labsPreviewFeatures = lib.mkOption {
        type = lib.types.listOf (lib.types.strMatching "[a-z0-9_]+\\.[a-z0-9_]+");
        default = [ ];
        description = ''
          Labs preview features (Home Assistant's own labs system,
          Settings, System, Labs) the unit turns on at every start. The
          ids are `domain.feature`, as the labs registry of the deployed
          package names them (homeassistant/generated/labs.py); there is
          no YAML option, the features live in Home Assistant's core.labs
          store, and the config gate fails the build on an id the deployed
          package does not register. The unit merges the declared features
          into the store before every start, beside whatever the owner has
          toggled there. Nix adds and never removes: a feature dropped
          from the list stays on until it is toggled off in the
          interface, and a feature switched off there comes back with the
          next restart while the list carries it.
        '';
      };

      options.services.home-assistant.phone = lib.mkOption {
        type = lib.types.strMatching "[a-z0-9_]+";
        default = "motorola_edge_60";
        description = ''
          Entity id part of the owner's phone in Home Assistant: its sensors
          are sensor.<phone>_<name> and binary_sensor.<phone>_<name>, its
          tracker device_tracker.<phone>. Every module that reads the phone
          (health, sleep) takes it from here.
        '';
      };

      options.services.home-assistant.monitorTag = {
        enable =
          lib.mkEnableOption ''
            the automation that switches the metered plug on or off when the
            owner's phone scans its NFC tag
          ''
          // {
            default = true;
          };

        tagId = lib.mkOption {
          type = lib.types.strMatching "[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}";
          # The id Home Assistant gave the tag when the phone first read it
          # (tag store, 2026-12-15); the owner wrote it on the tag.
          default = "4292c04d-e78e-4857-aa97-9d1711e568ff";
          description = ''
            Id of the NFC tag, as it stands in Home Assistant's tag list
            (Settings, Devices and services, Tags). A tag written as a Home
            Assistant tag carries this id.
          '';
        };

        plug = lib.mkOption {
          type = lib.types.strMatching "switch\\.[a-z0-9_]+";
          # Entity id of the Shelly integration's relay: the device name the
          # owner gave the plug (lg monitor 1), its MAC suffix and the
          # channel, joined by underscores.
          default = "switch.shellyplugmg3_70af09f3e538_lg_monitor_1_left";
          description = ''
            The switch entity the scan toggles: the metered plug's relay.
            It follows the name the plug carries in the Shelly integration,
            so renaming the plug there moves this default.
          '';
        };
      };

      options.services.home-assistant.configCheck = lib.mkOption {
        type = lib.types.package;
        internal = true;
        readOnly = true;
        default = configCheck;
        description = ''
          Build-time gate over the rendered configuration.yaml (Home
          Assistant's own config check at the deployed version): fails on
          every error and warning the check reports, on the rejections it
          only logs, and on a component the YAML names that the check did
          not validate; counts a Python package at another version than Home
          Assistant's pin as installed when the deployed package carries it;
          and fails on a script action that names, not as a template, a
          service the deployed package has not and no declared script answers
          to (configCheckAllowActions lists the exceptions), and on a
          dashboard feature type the deployed frontend does not have, on an
          integration the owner adds in the interface that the unit's module
          path cannot load (the custom components included), and on a custom
          card type a dashboard names that no registered resource file
          defines. Its output holds the JSON report as result.json. Internal:
          scripts/negative-test-lints.sh builds it directly.
        '';
      };

      # A sibling and not a sub-option of configCheck: the module system
      # allows sub-options under an option whose type supports them only, and
      # configCheck is a package (it is built as one).
      options.services.home-assistant.configCheckAllowActions = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = ''
          Service names the config gate accepts in a script action although
          the deployed package describes none: services that are registered
          at runtime only, such as notify.<target> (the notify integration
          has one service per target). One full name per entry. The gate
          fails the build on every other service a script action names that
          is neither a template nor one the package has.
        '';
      };

      options.services.home-assistant.customCards = lib.mkOption {
        type = lib.types.listOf (
          lib.types.submodule {
            options = {
              type = lib.mkOption {
                type = lib.types.strMatching "[a-z0-9]+(-[a-z0-9]+)*";
                description = ''
                  The card type as the dashboard names it after `custom:`
                  (for example `webos-touchpad`).
                '';
              };
              file = lib.mkOption {
                type = lib.types.path;
                description = ''
                  The JavaScript file that defines the element, a call of
                  customElements.define with the type as its first argument.
                  A module whose dashboard names a custom card registers it
                  here; the config gate reads the file for the definition,
                  because the page shows "Custom element doesn't exist" and
                  nothing fails at build time otherwise.
                '';
              };
            };
          }
        );
        default = [ ];
        description = ''
          Every `custom:` card type a dashboard of another module names, with
          the file that defines it. This module's own dashboards (the energy
          cost dashboard and the Airspace card) are read here without an
          entry.
        '';
      };

      options.services.home-assistant.httpStore = lib.mkOption {
        type = lib.types.package;
        internal = true;
        readOnly = true;
        default = httpStore;
        description = ''
          The HTTP settings store the unit seeds at its first start, in
          Home Assistant's own format. Internal: scripts/negative-test-lints.sh
          builds it directly.
        '';
      };

      options.services.home-assistant.locationScript = lib.mkOption {
        type = lib.types.package;
        internal = true;
        readOnly = true;
        default = locationScript;
        description = ''
          The script that writes the home location from three sops secrets
          into Home Assistant's core config store. Internal: the selftest in
          flake/parts/checks/selftests.nix runs it directly.
        '';
      };

      options.services.home-assistant.zonesScript = lib.mkOption {
        type = lib.types.package;
        internal = true;
        readOnly = true;
        default = zonesScript;
        description = ''
          The script that writes the zones from the sops secret into Home
          Assistant's zone store. Internal: the selftest in
          flake/parts/checks/selftests.nix runs it directly.
        '';
      };

      options.services.home-assistant.labsScript = lib.mkOption {
        type = lib.types.package;
        internal = true;
        readOnly = true;
        default = labsScript;
        description = ''
          The script that merges the labs preview features into Home
          Assistant's core.labs store. Internal: the selftest in
          flake/parts/checks/selftests.nix runs it directly.
        '';
      };

      options.services.home-assistant.resourcesScript = lib.mkOption {
        type = lib.types.package;
        internal = true;
        readOnly = true;
        default = resourcesScript;
        description = ''
          The script that merges the dashboard resources Nix registers into
          Home Assistant's Lovelace resource store. Internal: the selftest in
          flake/parts/checks/selftests.nix runs it directly.
        '';
      };

      options.services.home-assistant.grimmoryEntryScript = lib.mkOption {
        type = lib.types.package;
        internal = true;
        readOnly = true;
        default = grimmoryEntryScript;
        description = ''
          The script that seeds the Grimmory integration's config entry into
          Home Assistant's config-entry store from the sops admin account.
          Internal: the selftest in flake/parts/checks/selftests.nix runs it
          directly.
        '';
      };

      options.services.home-assistant.overviewScript = lib.mkOption {
        type = lib.types.package;
        internal = true;
        readOnly = true;
        default = overviewScript;
        description = ''
          The script that merges the Overview's tiles and shortcuts into
          Home Assistant's frontend settings store. Internal: the selftest
          in flake/parts/checks/selftests.nix runs it directly.
        '';
      };

      options.services.home-assistant.overviewLabelsScript = lib.mkOption {
        type = lib.types.package;
        internal = true;
        readOnly = true;
        default = overviewLabelsScript;
        description = ''
          The script that sets the Overview's labels in Home Assistant's
          entity registry. Internal: the selftest in
          flake/parts/checks/selftests.nix runs it directly.
        '';
      };

      options.services.home-assistant.overview = {
        enable = lib.mkEnableOption ''
          Home Assistant's own Overview (/home/overview, the page the
          instance opens on): the tiles, the shortcuts and the labels
          declared here are merged into the frontend's stores before every
          start, because the panel takes neither YAML nor a dashboard
          config. Nix adds and sets, it never removes: a declared tile or
          shortcut removed in the interface comes back with the next
          start, one added there stays after the declared ones, and a name
          changed there is the declared one again after the next start
        '';

        favorites = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = overviewTiles;
          description = ''
            The entities shown as tiles under Favorites, in this order and
            before whatever the owner added in the interface. Each must be
            an entity this module or the health module defines (an
            assertion fails the build on any other). A tile is a plain
            card: the entity's state, its area, and the history the
            detail dialog opens on tap. What a tile is called is the
            entity's name in the entity registry, see labels
          '';
        };

        shortcuts = lib.mkOption {
          type = lib.types.listOf (
            lib.types.submodule {
              options = {
                path = lib.mkOption {
                  type = lib.types.strMatching "/.*";
                  description = ''
                    The path the shortcut opens: a dashboard's path, with the
                    path or the index of one of its views after it. It must
                    be one of the dashboards the configuration serves (an
                    assertion fails the build on any other)
                  '';
                };
                label = lib.mkOption {
                  type = lib.types.str;
                  description = "The text on the shortcut's card.";
                };
                icon = lib.mkOption {
                  type = lib.types.str;
                  description = "The card's icon, an mdi: name.";
                };
                color = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  description = ''
                    The card's color, as the shortcut editor names it
                    (amber, red, blue, ...). Null leaves the theme's.
                  '';
                };
              };
            }
          );
          default = overviewShortcuts;
          description = ''
            The custom shortcuts under Summaries, in this order. A
            shortcut is known by its path: one the store already has
            carries the declared label, icon and color where it sits, one
            it lacks is appended, and the owner's other shortcuts and the
            summaries the frontend offers stay as they are
          '';
        };

        labels = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submodule {
              options = {
                name = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  description = ''
                    The name the entity shows in the interface: on the
                    Overview, in History and on every dashboard that shows
                    no name of its own. A tile is 178 px wide on a desktop,
                    so a name past about 14 characters is cut. Null leaves
                    what the entity registry has.
                  '';
                };
                icon = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  description = ''
                    The entity's icon, an mdi: name. Null leaves what the
                    entity registry has.
                  '';
                };
              };
            }
          );
          default = overviewLabels;
          description = ''
            The name and icon of the entities of the Overview, by entity
            id, set in the entity registry before every start. Each must
            be an entity this module or the health module defines (an
            assertion fails the build on any other). An entity that
            belongs to a device is skipped and named in the journal: the
            interface shows such a name behind the device's, which no
            registry name changes. An entity the registry does not have
            yet is skipped the same way and gets its label at the next
            start, which is how a rebuilt instance gets all of them
          '';
        };
      };

      options.services.home-assistant.energyDashboard = {
        enable = lib.mkEnableOption ''
          Home Assistant's own Energy dashboard (/energy) and its summary
          on the Overview, over the metered plug: the unit seeds the energy
          preferences store at its first start with the plug's energy
          sensor as the grid source. Home Assistant owns the file from
          then on, so what the owner configures in the interface stays. To
          apply the seed again: stop the unit, delete .storage/energy,
          start. The dashboard prices nothing on purpose: the price helper
          stays the single price source, and the Energy cost dashboard is
          where the PLN figures live
        '';
      };

      options.services.home-assistant.location = {
        enable = lib.mkEnableOption ''
          the home location from sops secrets: the keys
          home_assistant_latitude, home_assistant_longitude and
          home_assistant_elevation of home-assistant.yaml are written into
          Home Assistant's own core config store before every start, so the
          coordinates are in neither this repository nor the nix store. A
          key that is missing or not a number leaves the location alone
        '';
      };

      options.services.home-assistant.zones = {
        enable = lib.mkEnableOption ''
          the GPS zones from a sops secret: the key home_assistant_zones of
          home-assistant.yaml holds the zones as one JSON array and is
          written into Home Assistant's own zone store before every start,
          so the coordinates are in neither this repository nor the nix
          store. Nix adds and updates the declared zones by id; a zone the
          owner made in Home Assistant that Nix does not declare stays. A
          secret that is missing or not a valid zones array leaves the
          zones alone
        '';
      };

      options.services.home-assistant.xiaomiMonitor = {
        enable = lib.mkEnableOption ''
          the reading of the Xiaomi temperature and humidity monitor
          (LYWSD03MMC) through the xiaomi_ble integration: the patched
          library and integration keep one Bluetooth connection to the
          sensor, and every value it pushes and every point it answers
          becomes an entity of Home Assistant. A monitor that is switched
          off is left alone, and Home Assistant shows of it only what the
          integration shows without the patches
        '';

        mode = lib.mkOption {
          type = lib.types.enum [
            "connected"
            "polled"
          ];
          default = "connected";
          description = ''
            connected keeps one connection to the sensor and shows every
            frame it pushes as the frame arrives; polled connects for one
            read every pollIntervalSeconds and lets go in between, which
            costs the battery far less
          '';
        };

        pollIntervalSeconds = lib.mkOption {
          type = lib.types.nullOr lib.types.ints.positive;
          default = null;
          description = ''
            How often the battery and the stored pair of the sensor are
            read on the open connection (mode connected), or how often the
            sensor is connected for one read (mode polled). null keeps the
            default of the mode: sixty seconds connected, three hundred
            polled
          '';
        };
      };

      options.services.home-assistant.airspace = {
        enable = lib.mkEnableOption ''
          the Airspace dashboard (/airspace-3d): the Airspace 3D card over the
          sensor of the Flightradar24 integration, which the owner adds in
          the interface once the component is in the unit
        '';

        cardPackage = lib.mkOption {
          type = lib.types.package;
          default = pkgs.callPackage ../../../pkgs/airspace-3d-card.nix { };
          description = ''
            The Airspace 3D card: one JavaScript module in the root of the
            package (passthru.entrypoint names it).
          '';
        };

        card = lib.mkOption {
          type = lib.types.attrsOf lib.types.anything;
          default = { };
          description = ''
            The card's configuration, over the defaults this module renders
            (ring_unit km, rings 5, 10 and 20) and under its type, which is
            fixed. The card reads sensor.flightradar24_current_in_area by
            default and takes the home position from Home Assistant, so
            latitude and longitude belong in no file of this repository: an
            assertion fails the build on either key. The places the card
            marks are public in the repository too; name landmarks, never
            the home.
          '';
        };
      };

      options.services.home-assistant.displays = {
        enable = lib.mkEnableOption ''
          the display sensors: what the monitor and the TV are doing, read
          from the display-telemetry sampler (services.display-telemetry),
          how many hours the load behind the metered plug drew power, and
          the action that wakes the television (script.turn_on_television)
        '';

        staleSeconds = lib.mkOption {
          type = lib.types.ints.positive;
          default = 90;
          description = ''
            A display telemetry sample older than this many seconds turns
            every display sensor unavailable, so a dead sampler cannot pass
            old readings off as current ones. Six sampler intervals at the
            default: one missed sample is no outage.
          '';
        };

        monitorConnector = lib.mkOption {
          type = lib.types.strMatching "[A-Za-z0-9-]+";
          default = "DP-1";
          description = "The DRM connector of the monitor, as services.display-telemetry.displays names it.";
        };

        tvConnector = lib.mkOption {
          type = lib.types.strMatching "[A-Za-z0-9-]+";
          default = "DP-2";
          description = "The DRM connector of the TV, as services.display-telemetry.displays names it.";
        };

        tvMac = lib.mkOption {
          type = lib.types.strMatching "([0-9a-f]{2}:){5}[0-9a-f]{2}";
          default = (import ../../../platforms/common/television-facts.nix).mac;
          description = ''
            The network address of the television, the one a magic packet
            names to wake it: the address of its Wi-Fi interface (read on the
            set as wlan0 on 2026-12-20; its Ethernet interface is not
            connected and has another address).
          '';
        };

        tvEntity = lib.mkOption {
          type = lib.types.strMatching "media_player\\.[a-z0-9_]+";
          default = "media_player.television";
          description = ''
            The television's media player: the entity of the integration the
            home-assistant-television module pairs. The TV state reads it:
            the set is up while the entity reads "on" and in standby while
            it reads "off" or "unavailable". Without the entity (the set
            is not paired) the TV state is the kernel's view of the
            connector.
          '';
        };

        loadWatts = lib.mkOption {
          type = lib.types.addCheck lib.types.number (watts: watts >= 0);
          default = 5;
          description = ''
            From this many watts up the metered plug counts as under load.
            A display that shows a picture draws tens of watts (the display
            behind the plug read 24.7 W through the night of 13 December
            2026); one in standby stays far below this.
          '';
        };
      };

      options.services.home-assistant.pocketId = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = ''
            Sign in through Pocket ID instead of a Home Assistant password.
            The auth_oidc custom component takes over Home Assistant's login
            page: the browser goes to Pocket ID, signs in with its passkey
            and comes back signed in as the owner account. The owner's
            password account stays as the break-glass login.
          '';
        };

        clientId = lib.mkOption {
          type = lib.types.strMatching "[a-z0-9][a-z0-9-]*";
          default = "home-assistant";
          description = ''
            Id of the Pocket ID client this module registers for Home
            Assistant (a public client with PKCE). Another id registers a
            second client and leaves the first behind.
          '';
        };
      };

      options.services.home-assistant.announcements = {
        enable = lib.mkEnableOption ''
          spoken announcements on a Google Cast speaker: the Cast
          integration (the speaker becomes a media player), a local
          text-to-speech server (Wyoming Piper, its voice from the Nix
          store) and the action script.announce that reads a text on the
          speaker
        '';

        speaker = lib.mkOption {
          type = lib.types.strMatching ".*[A-Za-z0-9].*";
          default = "NestAudio6203";
          description = ''
            The Google Cast device that speaks, by the name the Google Home
            app shows for it. Its media player is media_player. followed by
            the name in lower case, every run of other characters as one
            underscore.
          '';
        };

        voice = lib.mkOption {
          type = lib.types.enum (builtins.attrNames piperVoices);
          default = "en_GB-vctk-medium";
          description = ''
            The Piper voice that reads announcements. A voice's model is
            part of the Nix store, so the speech server needs no network and
            the store shows which model speaks. To offer another voice add
            it to piperVoices in the module.
          '';
        };

        voiceSpeaker = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = "p249";
          description = ''
            The speaker inside a multi-speaker voice (a corpus voice such as
            vctk, whose 109 speakers carry the recorded accents): the id the
            corpus metadata names, passed as the server's --speaker default
            and beside options.voice in script.announce. Null for a
            single-speaker voice.
          '';
        };

        clipAddress = lib.mkOption {
          type = lib.types.str;
          internal = true;
          readOnly = true;
          default = clipAddress;
          description = ''
            The address the speaker fetches a clip from and Caddy serves it
            on (modules/nixos/services/caddy.nix reads it here). Internal:
            homeassistant.internal_url and the Caddy site are this one value.
          '';
        };
      };

      config = lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = httpConfig.server_host == "127.0.0.1";
            message = "services.home-assistant: http.server_host must stay \"127.0.0.1\": the registry vHost is the only way in, and a wider bind puts the not-yet-onboarded server on every interface";
          }
          {
            # The start links a YAML dashboard's file into the state directory
            # from /etc/home-assistant (dashboardLinkCommands): one whose file
            # nothing renders would open empty, with no cause named anywhere.
            assertion = dashboardFilesNotRendered == [ ];
            message = ''services.home-assistant: a dashboard in YAML mode names a file nothing renders under /etc/home-assistant: ${lib.concatStringsSep ", " dashboardFilesNotRendered}. Render it (environment.etc."home-assistant/<file>".source) or the dashboard opens empty.'';
          }
          {
            # The upstream module's config type fills latitude and longitude
            # in as null: a set coordinate is a value that is not null.
            assertion =
              (lib.attrByPath [ "homeassistant" "latitude" ] null cfg.config) == null
              && (lib.attrByPath [ "homeassistant" "longitude" ] null cfg.config) == null;
            message = "services.home-assistant.config must not carry latitude or longitude under homeassistant: this repository is public and configuration.yaml lands world-readable in the nix store; the location comes from the sops secrets behind services.home-assistant.location";
          }
          {
            assertion = !(cfg.config ? zone) || cfg.config.zone == null;
            message = "services.home-assistant.config must not carry a zone block: this repository is public and configuration.yaml lands world-readable in the nix store; the GPS zones come from the sops secret behind services.home-assistant.zones";
          }
          {
            assertion =
              httpConfig.use_x_forwarded_for
              && builtins.all (proxy: builtins.elem proxy loopback) httpConfig.trusted_proxies;
            message = "services.home-assistant: http.trusted_proxies must list loopback addresses only, with use_x_forwarded_for on: a LAN address there lets that client choose its own X-Forwarded-For";
          }
          {
            assertion = httpConfig.server_port == port;
            message = "services.home-assistant: http.server_port must be the registered port (lib/ports.nix home-assistant): the vHost and the Gatus checks dial that number";
          }
          {
            assertion = monitorTag.enable -> (cfg.config ? automation && cfg.config.automation != [ ]);
            message = "services.home-assistant: the monitor tag automation must reach configuration.yaml: without an automation key Home Assistant reads no automation at all (the 2026-12-15 tag scan did nothing)";
          }
          {
            assertion = builtins.elem "shelly" cfg.extraComponents;
            message = "services.home-assistant: extraComponents must carry \"shelly\": it is the integration this deployment exists for and nixpkgs' default component list does not include it";
          }
          {
            assertion = builtins.elem "xiaomi_ble" cfg.extraComponents;
            message = "services.home-assistant: extraComponents must carry \"xiaomi_ble\": it is the integration that reads the owner's Bluetooth temperature and humidity sensor. The config gate proves that every entry of the list loads, not that this one is in it, so a list written without it silences the sensor and no gate turns red";
          }
          {
            # The way the monitor is read reaches the sensor's library through
            # the environment of the unit: the library reads it when imported.
            # A switched-off monitor must be told so, or the library keeps
            # its own default and connects anyway
            assertion =
              !cfg.enable
              || builtins.any (
                line:
                lib.hasPrefix "XIAOMI_BLE_LYWSD03MMC_MODE=${if cfg.xiaomiMonitor.enable then cfg.xiaomiMonitor.mode else "off"}" line
              ) config.systemd.services.home-assistant.serviceConfig.Environment;
            message = "services.home-assistant.xiaomiMonitor: the unit of Home Assistant does not hand the mode to Home Assistant (XIAOMI_BLE_LYWSD03MMC_MODE is missing from its Environment)";
          }
          {
            assertion =
              !cfg.xiaomiMonitor.enable
              || cfg.xiaomiMonitor.pollIntervalSeconds == null
              || builtins.any (
                line:
                lib.hasPrefix "XIAOMI_BLE_LYWSD03MMC_INTERVAL=${toString cfg.xiaomiMonitor.pollIntervalSeconds}" line
              ) config.systemd.services.home-assistant.serviceConfig.Environment;
            message = "services.home-assistant.xiaomiMonitor: the unit of Home Assistant does not hand the poll interval to Home Assistant";
          }
          {
            assertion = !grimmoryEnabled || grimmoryAdminPasswordPath != null;
            message = "services.home-assistant: services.grimmory is enabled but sops.secrets.grimmory_admin_password is missing (services.sops-config), so the Grimmory integration's config entry cannot be seeded";
          }
          {
            assertion =
              !grimmoryEntryEnabled
              || lib.any (
                line:
                lib.isString line
                && lib.hasPrefix "+" line
                && lib.hasInfix "home-assistant-grimmory-entry.py" line
              ) (lib.toList (config.systemd.services.home-assistant.serviceConfig.ExecStartPre or [ ]));
            message = "services.home-assistant: the unit does not carry the root step that seeds the Grimmory config entry (home-assistant-grimmory-entry.py): the integration would be installed and never configured";
          }
          {
            assertion = !(cfg.config ? http) || cfg.config.http == null;
            message = "services.home-assistant.config must not carry an http block: Home Assistant keeps its HTTP settings in the store this module seeds at the first start, and an http block in YAML is staged as a trial that restarts the server onto the default bind five minutes later";
          }
          {
            assertion =
              dashboardEntities != [ ] && lib.all (entity: builtins.elem entity moduleEntities) dashboardEntities;
            message = "services.home-assistant: the Energy cost dashboard names an entity this module does not define: ${builtins.concatStringsSep ", " (lib.subtractLists moduleEntities dashboardEntities)} (a typo there is a card reading \"Entity not found\" and no error at build time)";
          }
          {
            # A tile of the Overview is a bare entity id in a store no check of
            # Home Assistant reads: an id that does not exist renders no tile
            # at all (measured, 2026-12-17).
            assertion =
              !cfg.overview.enable
              || builtins.all (entity: builtins.elem entity overviewKnownEntities) cfg.overview.favorites;
            message = "services.home-assistant: the Overview names an entity this module does not define: ${builtins.concatStringsSep ", " (lib.subtractLists overviewKnownEntities cfg.overview.favorites)} (an entity that does not exist renders no tile at all, and no error at build time)";
          }
          {
            assertion =
              !cfg.overview.enable
              || builtins.all (entity: builtins.elem entity overviewKnownEntities) (
                builtins.attrNames cfg.overview.labels
              );
            message = "services.home-assistant: the Overview labels an entity this module does not define: ${builtins.concatStringsSep ", " (lib.subtractLists overviewKnownEntities (builtins.attrNames cfg.overview.labels))}";
          }
          {
            assertion =
              !cfg.overview.enable
              || builtins.all (
                shortcut:
                builtins.any (
                  dashboard: shortcut.path == dashboard || lib.hasPrefix "${dashboard}/" shortcut.path
                ) overviewDashboards
              ) cfg.overview.shortcuts;
            message = "services.home-assistant: the Overview has a shortcut to a path no dashboard of this configuration serves: ${
              builtins.concatStringsSep ", " (map (shortcut: shortcut.path) cfg.overview.shortcuts)
            } (it opens an empty page and no error at build time)";
          }
          {
            # The tile, the label and the shortcut of the sleep module hang on
            # one flag. It must be the module's own switch: a flag that reads
            # another name is false, and all three are gone without one word
            # (the Overview had no Sleep tile from 2026-12-18 to 2026-12-23).
            assertion =
              !(config.services.home-assistant.sleep.enable or false)
              || (
                builtins.elem sleepCfg.stateEntity overviewTiles
                && builtins.elem sleepCfg.stateEntity overviewKnownEntities
                && builtins.elem sleepCfg.stateEntity (builtins.attrNames overviewLabels)
                && builtins.elem sleepCfg.dashboardPath overviewDashboards
                && builtins.any (
                  shortcut: shortcut.label == "Sleep" && shortcut.path == sleepCfg.dashboardPath
                ) overviewShortcuts
              );
            message = "services.home-assistant: the sleep module is on and the Overview does not carry its tile, its label, its known entity or its shortcut: the flag sleepEnabled must read services.home-assistant.sleep.enable, the module's own switch (a flag that reads another name is false and drops all of them without one word)";
          }
          {
            # The display sensors read the sampler's file; without the
            # sampler they would be unavailable for good and say nothing
            # about why.
            assertion = !displays.enable || config.services.display-telemetry.enable;
            message = "services.home-assistant.displays needs services.display-telemetry (the sampler that publishes the display telemetry file the display sensors read)";
          }
          (
            let
              # The metered plug sensors and the display sensors are joined
              # into one template list. A merge that replaces the list instead
              # of extending it (a "//" on the config, 2026-12-14) drops them
              # from the YAML while every component still validates. This
              # reads the list Home Assistant will load and names what is
              # missing.
              expected = [
                "metered_plug_power"
                "metered_plug_energy"
                "metered_plug_cost_today"
                "metered_plug_cost_this_month"
                "metered_plug_cost_per_day"
              ]
              ++ lib.optionals displays.enable (map (sensor: sensor.unique_id) displaySensors);
              rendered = map (sensor: sensor.unique_id or null) (haConfig.template.sensor or [ ]);
              missing = builtins.filter (uniqueId: !builtins.elem uniqueId rendered) expected;
            in
            {
              assertion = missing == [ ];
              message = "services.home-assistant: template sensors this module defines are missing from the configuration Home Assistant loads (a merge replaced the list?): ${builtins.concatStringsSep ", " missing}";
            }
          )
          (
            let
              # Jinja's tests are infix: "x is none", "x is defined". The
              # filters startswith, endswith and contains are tests in no
              # template engine: "x is startswith(y)" passes every structural
              # check, Home Assistant fails the render and the sensor reads
              # unknown (monitor_state, 2026-12-15, for ten hours). The
              # config gate validates what a component names and never
              # renders a template, so this reads every string of the
              # template sensors for the slip.
              stringsIn =
                value:
                if builtins.isString value then
                  [ value ]
                else if builtins.isAttrs value then
                  builtins.concatLists (map stringsIn (builtins.attrValues value))
                else if builtins.isList value then
                  builtins.concatLists (map stringsIn value)
                else
                  [ ];
              filterAsTest = builtins.match ".*[ (|]is +(startswith|endswith|contains|lower|upper|trim|replace|tojson|wordcount|regex_match)\\(.*";
              offenders = builtins.filter (text: filterAsTest text != null) (
                stringsIn (haConfig.template or { })
              );
            in
            {
              assertion = offenders == [ ];
              message = "services.home-assistant: a template sensor uses a filter as a Jinja test (${
                builtins.substring 0 60 (builtins.head (offenders ++ [ "" ]))
              }): Jinja has no such test, Home Assistant fails the render and the sensor reads unknown. Use the filter or the string method: (value | default(\"\")).startswith(\"x\")";
            }
          )
          {
            assertion = !cfg.pocketId.enable || pocketIdClientRegistered;
            message = "services.home-assistant: Pocket ID sign-in is on, but the Pocket ID client it needs is not registered. services.integration.home-assistant.oidc must be the client this module declares: the clientId under services.home-assistant.pocketId, callback ${url}/auth/oidc/callback, public with PKCE. Pocket ID refuses the sign-in redirect otherwise";
          }
          {
            assertion =
              !cfg.pocketId.enable
              || builtins.any (
                component: builtins.pathExists "${component}/custom_components/auth_oidc"
              ) cfg.customComponents;
            message = "services.home-assistant.customComponents must carry auth_oidc while Pocket ID sign-in is on: it is the integration whose YAML key services.home-assistant.config renders";
          }
          {
            assertion =
              !cfg.airspace.enable
              || builtins.any (
                component: builtins.pathExists "${component}/custom_components/flightradar24"
              ) cfg.customComponents;
            message = "services.home-assistant.customComponents must carry flightradar24 while the Airspace dashboard is on: the card reads the sensor of that integration";
          }
          {
            assertion =
              !grimmoryEnabled
              || builtins.any (
                component: builtins.pathExists "${component}/custom_components/grimmory"
              ) cfg.customComponents;
            message = "services.home-assistant.customComponents must carry grimmory while services.grimmory is enabled: the integration is how Home Assistant reads the ebook library";
          }
          {
            assertion =
              !cfg.airspace.enable || !(cfg.airspace.card ? latitude || cfg.airspace.card ? longitude);
            message = "services.home-assistant.airspace.card must not carry latitude or longitude: this repository is public, and the card takes the home position from Home Assistant";
          }
          {
            # The YAML key and the registry entry are two readings of one id:
            # a split between them is a redirect Pocket ID refuses.
            assertion =
              !cfg.pocketId.enable
              || (pocketIdClientRegistered && pocketIdClient.clientId == haConfig.auth_oidc.client_id);
            message = "services.home-assistant: the registry entry must register the client configuration.yaml names (auth_oidc client_id): Pocket ID answers a client it does not know with an error page at sign-in, and nothing says so at build time";
          }
          {
            assertion =
              !cfg.pocketId.enable
              || (lib.attrByPath [ "homeassistant" "auth_providers" ] null cfg.config) == null
              || cfg.config.homeassistant.auth_providers == [ ];
            message = "services.home-assistant.config must not name auth_providers under homeassistant while Pocket ID sign-in is on: Home Assistant loads a listed provider from its own package only, and the sign-in links a Pocket ID identity to an account of the password provider, which must stay in place";
          }
          {
            assertion =
              !speech.enable
              || (builtins.elem "cast" cfg.extraComponents && builtins.elem "wyoming" cfg.extraComponents);
            message = "services.home-assistant: extraComponents must carry \"cast\" and \"wyoming\" while announcements are on: cast makes the speaker a media player and wyoming loads the speech server's entity, and script.announce fails at its first call without them";
          }
          {
            assertion = !speech.enable || cfg.config.homeassistant.internal_url == speech.clipAddress;
            message = "services.home-assistant: homeassistant.internal_url must be the clip address (${speech.clipAddress}) while announcements are on: Home Assistant builds the address of a synthesized clip from it, and the speaker resolves no LAN name and trusts no private certificate";
          }
          {
            # The site at the clip address (modules/nixos/services/caddy.nix)
            # is the speaker's only path to a clip.
            assertion = !speech.enable || config.services.caddy.enable;
            message = "services.home-assistant.announcements needs services.caddy: the site at ${speech.clipAddress} is the speaker's only path to a clip";
          }
          {
            # toListOf: the option accepts one value or a list. Read from the
            # RENDERED unit, so a later override that opens it fails here.
            assertion =
              !speech.enable
              || (
                lib.toList (
                  config.systemd.services."wyoming-piper-${speechServer}".serviceConfig.IPAddressDeny or [ ]
                ) == [ "any" ]
                &&
                  lib.toList (
                    config.systemd.services."wyoming-piper-${speechServer}".serviceConfig.IPAddressAllow or [ ]
                  ) == [ "localhost" ]
              );
            message = "services.home-assistant.announcements: the speech server must keep IPAddressDeny=any with IPAddressAllow=localhost: Home Assistant reaches it on loopback, and with the network open a voice file missing from the store would be fetched into the state directory instead of failing";
          }
        ];

        services.home-assistant = {
          config = haConfig;
          # default_config brings the frontend, history and discovery;
          # template, utility_meter and the helpers are picked up from the
          # config keys by the upstream module.
          extraComponents = [
            "default_config"
            "shelly"
            "energy"
            # Listens through the Bluetooth integration, so that entry must
            # stay on: switching it off silences every Bluetooth sensor.
            "xiaomi_ble"
          ]
          ++ lib.optionals speech.enable [
            "cast"
            "wyoming"
          ];
          inherit customComponents;
        };

        system.extraDependencies = [ cfg.configCheck ];

        environment.etc."home-assistant/http-store.json".source = httpStore;
        environment.etc."home-assistant/${dashboardFile}".source = dashboardYaml;
        environment.etc."home-assistant/${airspaceFile}".source = airspaceYaml;
        environment.etc."home-assistant/energy-store.json" = {
          inherit (cfg.energyDashboard) enable;
          source = energyStore;
        };

        systemd.services.home-assistant = {
          inherit onFailure;
          startLimitBurst = 5;
          # Home Assistant's speech entry retries until the speech server
          # answers; this order spares the first announcement after a boot
          # the retry.
          after = lib.optionals speech.enable [ "wyoming-piper-${speechServer}.service" ];
          wants = lib.optionals speech.enable [ "wyoming-piper-${speechServer}.service" ];
          startLimitIntervalSec = 300;
          # Appended to upstream's preStart (types.lines): first start only.
          # Home Assistant owns the store file from then on. To apply changed
          # settings from Nix again: stop the unit, delete the file, start.
          preStart = ''
                        if [ ! -e ${cfg.configDir}/.storage/http ]; then
                          mkdir -p ${cfg.configDir}/.storage
                          cp /etc/home-assistant/http-store.json ${cfg.configDir}/.storage/http
                          chmod 0600 ${cfg.configDir}/.storage/http
                        fi
                        # Every YAML dashboard is a link, so every generation's file shows
                        # without a copy step. A real file there is the owner's and stays.
                        # Home Assistant reads the file at every request and names no
                        # cause when it is missing: the Airspace dashboard opened empty
                        # from its first generation on because no step linked it.
            ${dashboardLinkCommands}
                        ${lib.optionalString cfg.location.enable ''
                          ${pythonWithHa}/bin/python ${locationScript} ${cfg.configDir} \
                            ${config.sops.secrets.home_assistant_latitude.path} \
                            ${config.sops.secrets.home_assistant_longitude.path} \
                            ${config.sops.secrets.home_assistant_elevation.path} || echo "home-assistant: the location was not applied; starting with the location Home Assistant has" >&2
                        ''}
                        ${lib.optionalString cfg.zones.enable ''
                          ${pythonWithHa}/bin/python ${zonesScript} ${cfg.configDir} \
                            ${config.sops.secrets.home_assistant_zones.path} || echo "home-assistant: the zones were not applied; starting with the zones Home Assistant has" >&2
                        ''}
                        ${lib.optionalString (cfg.labsPreviewFeatures != [ ]) ''
                          ${pythonWithHa}/bin/python ${labsScript} ${cfg.configDir} || echo "home-assistant: the labs preview features were not applied; starting with the state Home Assistant has" >&2
                        ''}
                        ${lib.optionalString cfg.overview.enable ''
                          ${pythonWithHa}/bin/python ${overviewScript} ${cfg.configDir} || echo "home-assistant: the Overview was not applied; starting with the Overview Home Assistant has" >&2
                          ${pythonWithHa}/bin/python ${overviewLabelsScript} ${cfg.configDir} || echo "home-assistant: the Overview labels were not applied; starting with the names Home Assistant has" >&2
                        ''}
                        ${lib.optionalString cfg.energyDashboard.enable ''
                          # First start only, like the HTTP settings store above.
                          if [ ! -e ${cfg.configDir}/.storage/energy ]; then
                            mkdir -p ${cfg.configDir}/.storage
                            cp /etc/home-assistant/energy-store.json ${cfg.configDir}/.storage/energy
                            chmod 0600 ${cfg.configDir}/.storage/energy
                          fi
                        ''}
                        ${lib.concatMapStringsSep "\n" (resource: ''
                          # The card's file is served from a link under the config dir's
                          # www, like the dashboard file: every generation's file, no
                          # copy step. A real directory there is the owner's and stays.
                          mkdir -p ${cfg.configDir}/www/${dirOf resource.directory}
                          if [ ! -e ${cfg.configDir}/www/${resource.directory} ] || [ -L ${cfg.configDir}/www/${resource.directory} ]; then
                            ln -sfn ${resource.package} ${cfg.configDir}/www/${resource.directory}
                          fi
                        '') lovelaceResources}
                        ${lib.optionalString (lovelaceResources != [ ]) ''
                          ${pythonWithHa}/bin/python ${resourcesScript} ${cfg.configDir} || echo "home-assistant: the dashboard resources were not applied; starting with the resources Home Assistant has" >&2
                        ''}
          '';
          # The sandbox is upstream's (ProtectSystem=strict, closed device
          # policy, its own capability set); this adds the fleet's memory
          # bound, restart policy and I/O tier.
          serviceConfig = lib.mkMerge [
            (harden { MemoryMax = "1G"; })
            (serviceDefaults { })
            ioTier.background
            # How the xiaomi_ble integration reads the monitor. The patched
            # library reads both when it is imported, so a change takes
            # effect with the restart that the switch gives a changed unit.
            # A monitor that is switched off is left alone: the library
            # answers like the one without the patch.
            {
              Environment = [
                "XIAOMI_BLE_LYWSD03MMC_MODE=${if cfg.xiaomiMonitor.enable then cfg.xiaomiMonitor.mode else "off"}"
              ]
              ++ lib.optionals (cfg.xiaomiMonitor.enable && cfg.xiaomiMonitor.pollIntervalSeconds != null) [
                "XIAOMI_BLE_LYWSD03MMC_INTERVAL=${toString cfg.xiaomiMonitor.pollIntervalSeconds}"
              ];
            }
            (lib.mkIf grimmoryEntryEnabled {
              # Root, before Home Assistant reads its config-entry store: seed
              # the Grimmory integration's entry when it is missing. The
              # television pairing step sets its own entry the same way.
              ExecStartPre = lib.mkAfter [
                "+${lib.concatStringsSep " " grimmoryEntryStep}"
              ];
            })
          ];
        };

        # The speech server, on the upstream NixOS module (services.wyoming),
        # reachable from Home Assistant only. This adds the fleet's restart
        # policy, memory bound and failure toast to upstream's sandbox.
        services.wyoming.piper.servers.${speechServer} = lib.mkIf speech.enable {
          enable = true;
          inherit (speech) voice;
          uri = "tcp://127.0.0.1:${toString speechPort}";
          # No announcement on the LAN: Home Assistant gets the address from
          # the entry docs/services/home-assistant.md creates once.
          zeroconf.enable = false;
          extraArgs = [
            # The voice from the Nix store (piperVoice), after upstream's
            # state directory: wyoming-piper searches its data directories in
            # order and takes the first one for what it ever downloads
            # (the network edge of the unit keeps that to nothing).
            "--data-dir"
            "${piperVoice}"
          ]
          ++ lib.optionals (speech.voiceSpeaker != null) [
            # The default speaker of a multi-speaker voice (2.5.4 takes the
            # corpus's name, e.g. p249; nixpkgs's typed speaker option is an
            # unsigned index for older piper, so this rides extraArgs).
            "--speaker"
            speech.voiceSpeaker
          ];
        };

        systemd.services."wyoming-piper-${speechServer}" = lib.mkIf speech.enable {
          inherit onFailure;
          serviceConfig = lib.mkMerge [
            # Eight cores, not harden's two: a 3.5 s sentence took 12 to 17 s
            # under the quota of two and 3.2 to 6.3 s under eight (2026-12-15,
            # load 133, the same sandbox), and nobody waits that long for an
            # announcement. Memory measured at 358 MB under eight cores.
            (harden {
              MemoryMax = "1G";
              CPUQuota = "800%";
            })
            (serviceDefaults { })
            ioTier.background
            # The network edge of the unit, not of a flag: loopback only. The
            # voice is in the store, and a file missing there must fail the
            # request, not be fetched into the state directory.
            {
              IPAddressAllow = "localhost";
              IPAddressDeny = "any";
            }
          ];
        };

        # Registry entry (docs/agents/integration-registry.md step 6): a
        # plain vHost, because the sign-in is Home Assistant's own (Pocket
        # ID through the auth_oidc component), never forward-auth.
        services.integration = lib.optionalAttrs (options ? services.integration) {
          home-assistant = {
            inherit port;
            subdomain = "hass";
            vHost.layer = "plain";
            monitored = true;
            # Home Assistant as a Pocket ID client (a native one, layer 1).
            # Public with PKCE: no secret exists to leak, and Pocket ID
            # accepts the callback only with the code challenge.
            # null when the sign-in is off, never an empty set: the registry
            # counts an entry that merely carries the key as a client and
            # then fails on its missing name.
            oidc =
              if cfg.pocketId.enable then
                {
                  name = "Home Assistant";
                  clientId = cfg.pocketId.clientId;
                  callbackURLs = [ "${url}/auth/oidc/callback" ];
                  isPublic = true;
                  pkceEnabled = true;
                  launchURL = "${url}/";
                }
              else
                null;
            checks = [
              {
                name = "Home Assistant";
                path = "/";
                interval = "60s";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*<title>Home Assistant</title>*)"
                  "[RESPONSE_TIME] < 2000"
                ];
                alert = "Home Assistant down — hass.${domain} unreachable, so the Shelly plug readings stop. Check: systemctl status home-assistant, journalctl -u home-assistant -n 50. Runbook: docs/services/home-assistant.md";
              }
              {
                # A view of the Python backend that needs no token. /api/ is
                # no probe: every anonymous 401 there is logged as a failed
                # login and raises a "Login attempt failed" notification in
                # the UI (the http component's ban middleware). 400 until the
                # owner account exists, 200 after; Caddy's 502 is the failure
                # this check is for.
                name = "Home Assistant Backend";
                path = "/auth/providers";
                interval = "60s";
                conditions = [
                  "[STATUS] < 500"
                  "[RESPONSE_TIME] < 2000"
                ];
                alert = "Home Assistant's backend no longer answers at hass.${domain} (the frontend check can stay green while views fail). Check: journalctl -u home-assistant -n 50. Runbook: docs/services/home-assistant.md";
              }
            ]
            ++ lib.optionals cfg.pocketId.enable [
              {
                # The component's own route, probed without a redirect: its
                # callback answers 400 without a sign-in cookie, and 404 when
                # the auth_oidc component is not loaded (Home Assistant then
                # serves its own password page). Not the door itself
                # (/auth/authorize, 302 to the welcome route): gatus follows a
                # 302 to its own host and port over https and fails, which
                # kept this check red from 2026-12-14 04:28 on. The
                # build-time config gate catches a missing component before
                # a switch; only this sees it live.
                name = "Home Assistant Sign-in";
                path = "/auth/oidc/callback";
                interval = "60s";
                conditions = [
                  "[STATUS] == 400"
                ];
                alert = "Home Assistant's OpenID component is not serving its routes (expected 400 on /auth/oidc/callback at hass.${domain}; 404 means auth_oidc is not loaded and the login page is Home Assistant's own password page). Check: journalctl -u home-assistant -n 50 (auth_oidc lines). Runbook: docs/services/home-assistant.md";
              }
            ]
            ++ lib.optionals speech.enable [
              {
                name = "Home Assistant Speech";
                url = "tcp://127.0.0.1:${toString speechPort}";
                interval = "60s";
                conditions = [ "[CONNECTED] == true" ];
                alert = "Home Assistant's speech server (wyoming-piper) no longer takes connections on 127.0.0.1:${toString speechPort}, so no announcement can be spoken. Check: journalctl -u wyoming-piper-${speechServer} -n 50. Runbook: docs/services/home-assistant.md";
              }
              {
                # The speaker's path to a clip, end to end: Caddy on the LAN
                # address proxies the clip path to Home Assistant, which
                # answers 404 for a clip it never made. Caddy down is a
                # refused connection, Home Assistant down is Caddy's 502.
                name = "Home Assistant Speaker Path";
                url = "${speech.clipAddress}/api/tts_proxy/healthcheck.wav";
                interval = "60s";
                # A switch that restarts Home Assistant kept it down from
                # 01:55:26 to 01:58:06 on 2026-12-26 (generation 1088): the
                # default threshold of 3 paged six seconds before it came
                # back. Eight failed probes tell a restart from a broken
                # path; a real one pages 8 to 13 minutes after the event.
                alertFailureThreshold = 8;
                conditions = [
                  "[STATUS] == 404"
                  "[RESPONSE_TIME] < 2000"
                ];
                alert = "The speaker can no longer fetch a clip from Home Assistant (expected 404 on ${speech.clipAddress}/api/tts_proxy/healthcheck.wav). Check: ss -ltn for the listener, journalctl -u caddy -u home-assistant -n 50. Runbook: docs/services/home-assistant.md";
              }
            ];
            homepage = {
              name = "Home Assistant";
              group = "Monitoring";
              description =
                "Shelly plug metering: display power in W, energy and cost in PLN"
                + lib.optionalString speech.enable "; spoken announcements on the Google Cast speaker";
              icon = "home-assistant.png";
            };
          };
        };
      };
    };
}
