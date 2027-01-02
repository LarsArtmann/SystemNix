# Smart audio routing: follows niri window focus to select HDMI audio output
_: {
  flake.nixosModules.smart-audio =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.services.smart-audio;

      smart-audio-daemon = pkgs.writeScriptBin "smart-audio-daemon" ''
        #!${pkgs.python3.interpreter}
        import json
        import os
        import selectors
        import subprocess
        import sys
        import time

        # "auto" resolves the GPU HDMI audio card at runtime — PCI addresses
        # on this host renumber after hard crashes (c5:00.1 -> c6:00.1,
        # 2026-08-31), which brickwalled every hardcoded variant into a
        # start-limit-hit crash-loop.
        DEVICE_NAME = os.environ.get("SMART_AUDIO_DEVICE_NAME", "auto")
        DEVICE_WAIT_SEC = 120

        try:
            OUTPUT_MAP = json.loads(os.environ.get("SMART_AUDIO_OUTPUTS", "{}"))
        except json.JSONDecodeError:
            print("[smart-audio] FATAL: invalid SMART_AUDIO_OUTPUTS JSON", file=sys.stderr)
            sys.exit(1)

        # A focus change must stay put for SETTLE_SEC before the profile is
        # switched, and two switches are kept COOLDOWN_SEC apart. Every
        # switch tears the HDMI sink down and re-creates it, so a pointer
        # merely crossing the outputs must not flip the audio (2026-12-03:
        # 46 switches in 14 days, several of them 3 s apart).
        SETTLE_SEC = float(os.environ.get("SMART_AUDIO_SETTLE_SEC", "1.0"))
        SWITCH_COOLDOWN_SEC = float(os.environ.get("SMART_AUDIO_COOLDOWN_SEC", "2.0"))

        device_id = None
        device_name = ""
        card_token = ""
        profile_map = {}
        current_output = None
        last_switch = 0.0
        workspace_outputs = {}


        def log(msg):
            print(f"[smart-audio] {msg}", flush=True)


        def niri_socket_answers(sock):
            r = subprocess.run(
                ["niri", "msg", "--json", "workspaces"],
                capture_output=True,
                text=True,
                env={**os.environ, "NIRI_SOCKET": sock},
            )
            return r.returncode == 0


        def find_niri_socket():
            sock = os.environ.get("NIRI_SOCKET", "")
            if sock and os.path.exists(sock):
                return sock
            runtime = os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")
            try:
                candidates = [
                    os.path.join(runtime, f)
                    for f in os.listdir(runtime)
                    if f.startswith("niri.") and f.endswith(".sock")
                ]
            except OSError:
                return None
            # A compositor that died uncleanly can leave its socket file behind;
            # test the newest first and never return one that does not answer.
            candidates = [c for c in candidates if os.path.exists(c)]
            candidates.sort(key=os.path.getmtime, reverse=True)
            for candidate in candidates:
                if niri_socket_answers(candidate):
                    return candidate
            return None


        def pw_dump():
            r = subprocess.run(["pw-dump"], capture_output=True, text=True)
            if r.returncode != 0:
                return []
            try:
                return json.loads(r.stdout)
            except json.JSONDecodeError:
                return []


        def device_from_obj(obj):
            props = obj.get("info", {}).get("props", {})
            params = obj.get("info", {}).get("params", {})
            pmap = {}
            for p in params.get("EnumProfile", []):
                name = p.get("name", "")
                idx = p.get("index")
                if name and idx is not None:
                    pmap[name] = idx
            return obj.get("id"), pmap, props.get("device.name", "")


        def init_device():
            """Resolve the HDMI audio device.

            An explicit SMART_AUDIO_DEVICE_NAME (full PipeWire device name)
            wins if it exists. "auto" (or an explicit name that no longer
            resolves) falls back to the first ALSA card whose profiles
            include HDMI outputs — i.e. the GPU's audio function. That makes
            the daemon immune to the post-crash PCI renumbering this host
            exhibits.
            """
            hdmi = None
            for obj in pw_dump():
                props = obj.get("info", {}).get("props", {})
                name = props.get("device.name", "")
                if not name.startswith("alsa_card."):
                    continue
                if DEVICE_NAME != "auto" and name == DEVICE_NAME:
                    return device_from_obj(obj)
                profiles = [
                    p.get("name", "")
                    for p in obj.get("info", {}).get("params", {}).get("EnumProfile", [])
                ]
                if hdmi is None and any("hdmi" in p for p in profiles):
                    hdmi = obj
            if hdmi is not None:
                return device_from_obj(hdmi)
            return None, {}, ""


        def resolve_device():
            """Re-resolve the HDMI device and its profile map.

            PipeWire object ids drift whenever a device re-registers
            (hotplug, profile flips). An id cached at startup can later
            point at a DIFFERENT card (2026-09-06 live incident: cached
            id 69 silently became the Ryzen analog card, so every
            "switch to DP-2" set the profile on the wrong device, the
            HDMI sink never appeared, and the check=False wpctl call
            swallowed the failure). The device NAME is stable, so it is
            resolved fresh before every profile switch.
            """
            global device_id, profile_map, device_name, card_token
            for obj in pw_dump():
                props = obj.get("info", {}).get("props", {})
                if props.get("device.name", "") == device_name:
                    did, pmap, _ = device_from_obj(obj)
                    if did is not None:
                        device_id, profile_map = did, pmap
                        return True
            # Name no longer resolves (e.g. PCI renumber after a crash):
            # fall back to the startup auto scan.
            did, pmap, name = init_device()
            if did is None:
                return False
            device_id, profile_map, device_name = did, pmap, name
            card_token = (
                device_name[len("alsa_card."):]
                if device_name.startswith("alsa_card.")
                else device_name
            )
            log(f"Device re-resolved to {device_name} (id={device_id})")
            return True


        def device_profile():
            """Profile PipeWire has ACTIVE on the HDMI card (its Profile param
            lists only the current one), or None when the card is gone."""
            for obj in pw_dump():
                props = obj.get("info", {}).get("props", {})
                if (
                    obj.get("type") == "PipeWire:Interface:Device"
                    and props.get("device.name", "") == device_name
                ):
                    active = obj.get("info", {}).get("params", {}).get("Profile") or []
                    return active[0].get("name") if active else None
            return None


        def find_sink_id(sink_name):
            for obj in pw_dump():
                if obj.get("type") != "PipeWire:Interface:Node":
                    continue
                props = obj.get("info", {}).get("props", {})
                if props.get("node.name") == sink_name:
                    return obj.get("id")
            return None


        def hdmi_sink_names():
            names = []
            for obj in pw_dump():
                if obj.get("type") != "PipeWire:Interface:Node":
                    continue
                name = obj.get("info", {}).get("props", {}).get("node.name", "")
                if "hdmi" in name:
                    names.append(name)
            return sorted(names)


        def switch_audio(target_output):
            global current_output, last_switch

            if target_output not in OUTPUT_MAP or target_output == current_output:
                return

            if not resolve_device():
                log("ERROR: HDMI device not present in PipeWire - cannot switch")
                return

            out_cfg = OUTPUT_MAP[target_output]
            profile_name = out_cfg.get("profileName", "")
            sink_name = out_cfg.get("sinkName", "").replace("{card}", card_token)
            profile_idx = profile_map.get(profile_name)

            if profile_idx is None:
                log(f"WARNING: profile '{profile_name}' not in profile map")
                return

            if device_profile() == profile_name:
                # Already there. Re-applying the profile tears the sink down
                # for nothing, which every daemon start used to do.
                log(f"Profile already {profile_name}; keeping the sink")
            else:
                log(f"Switching to {target_output} (device={device_id} profile={profile_name})")
                r = subprocess.run(
                    ["wpctl", "set-profile", str(device_id), str(profile_idx)],
                    capture_output=True, text=True,
                )
                if r.returncode != 0:
                    detail = (r.stderr or r.stdout or "").strip()
                    log(f"ERROR: wpctl set-profile rc={r.returncode}: {detail}")
                    return

                time.sleep(0.3)

            sink_node = find_sink_id(sink_name)
            if sink_node is None:
                time.sleep(0.5)
                sink_node = find_sink_id(sink_name)

            if sink_node is None:
                log(
                    f"ERROR: sink '{sink_name}' not found after profile switch; "
                    f"hdmi sinks: {hdmi_sink_names()}"
                )
                return

            subprocess.run(["wpctl", "set-default", str(sink_node)], check=False)
            current_output = target_output
            last_switch = time.time()
            log(f"Audio routed to {target_output} (node {sink_node})")


        FOCUS_EVENTS = {
            "WindowFocusChanged",
            "WindowFocusTimestampChanged",
            "WorkspaceFocused",
            "WorkspaceActiveWindowChanged",
        }


        def focused_output():
            """Output name of the currently focused workspace, or None."""
            r = subprocess.run(
                ["niri", "msg", "--json", "focused-window"],
                capture_output=True, text=True,
            )
            if r.returncode == 0:
                try:
                    win = json.loads(r.stdout)
                except json.JSONDecodeError:
                    win = None
                if isinstance(win, dict) and win.get("workspace_id") is not None:
                    return workspace_outputs.get(win["workspace_id"])
            # No focused window (e.g. empty workspace): fall back to focused workspace
            r = subprocess.run(
                ["niri", "msg", "--json", "workspaces"],
                capture_output=True, text=True,
            )
            if r.returncode == 0:
                try:
                    for ws in json.loads(r.stdout):
                        if ws.get("is_focused"):
                            return ws.get("output")
                except json.JSONDecodeError:
                    pass
            return None


        def on_event(line):
            """Track niri state; return the output focus now points at, or None."""
            global workspace_outputs

            try:
                event = json.loads(line)
            except json.JSONDecodeError:
                return None

            etype = next(iter(event), None)

            if etype == "WorkspacesChanged":
                for ws in event.get("WorkspacesChanged", {}).get("workspaces", []):
                    wid = ws.get("id")
                    if wid is not None:
                        workspace_outputs[wid] = ws.get("output", "")

            if etype in FOCUS_EVENTS or etype in ("WorkspacesChanged", "WindowsChanged"):
                return focused_output()
            return None


        def main():
            global device_id, profile_map, device_name, card_token

            deadline = time.time() + DEVICE_WAIT_SEC
            sock = find_niri_socket()
            while not sock:
                if time.time() >= deadline:
                    log("FATAL: niri socket not found — is niri running?")
                    sys.exit(1)
                log("waiting for the niri IPC socket...")
                time.sleep(1)
                sock = find_niri_socket()
            os.environ["NIRI_SOCKET"] = sock

            while True:
                device_id, profile_map, device_name = init_device()
                if device_id is not None:
                    break
                if time.time() >= deadline:
                    log(
                        "FATAL: no HDMI-capable ALSA device found after "
                        f"{DEVICE_WAIT_SEC}s (is PipeWire running?)"
                    )
                    sys.exit(1)
                log("waiting for PipeWire to enumerate the HDMI audio device...")
                time.sleep(2)
            card_token = (
                device_name[len("alsa_card."):]
                if device_name.startswith("alsa_card.")
                else device_name
            )

            log(f"Started (device={device_name} id={device_id} card={card_token})")
            log(f"Outputs: {list(OUTPUT_MAP.keys())}")

            # Prime workspace→output mapping from current niri state
            r = subprocess.run(
                ["niri", "msg", "--json", "workspaces"],
                capture_output=True, text=True,
            )
            if r.returncode == 0:
                try:
                    for ws in json.loads(r.stdout):
                        wid = ws.get("id")
                        if wid is not None:
                            workspace_outputs[wid] = ws.get("output", "")
                except json.JSONDecodeError:
                    pass

            target = focused_output()
            if target:
                switch_audio(target)

            # Listen to niri event stream
            log("Listening to niri event stream...")
            proc = subprocess.Popen(
                ["niri", "msg", "--json", "event-stream"],
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                # Line buffering keeps the pipe readable right when select()
                # reports it; a block-buffered reader could sit on a buffered
                # event while the fd looks idle.
                bufsize=1,
                text=True,
            )

            # Settle loop. A target is switched to only after it has been the
            # focused output, unchanged, for SETTLE_SEC; events keep draining
            # meanwhile (a sleeping reader would back the stream up). After a
            # switch the next one waits out SWITCH_COOLDOWN_SEC, since each
            # one rebuilds the sink.
            pending_target = None
            pending_since = 0.0
            selector = selectors.DefaultSelector()
            selector.register(proc.stdout, selectors.EVENT_READ)

            while True:
                timeout = None
                if pending_target is not None:
                    timeout = max(0.0, pending_since + SETTLE_SEC - time.time())

                if not selector.select(timeout):
                    target, pending_target = pending_target, None
                    remaining = last_switch + SWITCH_COOLDOWN_SEC - time.time()
                    if remaining > 0:
                        pending_target = target
                        pending_since = time.time() + remaining - SETTLE_SEC
                        continue
                    confirmed = focused_output()
                    if confirmed != target:
                        log(f"Not switching to {target}: focus is now {confirmed}")
                        continue
                    switch_audio(target)
                    continue

                line = proc.stdout.readline()
                if not line:
                    break
                target = on_event(line.strip()) if line.strip() else None
                if (
                    target
                    and target != current_output
                    and target != pending_target
                ):
                    pending_target = target
                    pending_since = time.time()

            rc = proc.wait()
            log(f"Event stream ended (rc={rc})")
            sys.exit(rc or 0)


        if __name__ == "__main__":
            main()
      '';
    in
    {
      options.services.smart-audio = {
        enable = lib.mkEnableOption "Smart audio routing based on niri window focus";

        deviceName = lib.mkOption {
          type = lib.types.str;
          default = "auto";
          description = ''
            PipeWire device name of the HDMI audio controller, or "auto" to
            resolve the ALSA card offering HDMI profiles (the GPU audio
            function) at startup. PCI addresses on this host renumber after
            hard crashes (c5:00.1 -> c6:00.1, 2026-08-31) — prefer "auto".
          '';
        };

        settleSeconds = lib.mkOption {
          type = lib.types.numbers.positive;
          default = 1.0;
          description = ''
            How long focus must rest on another output, unchanged, before the
            HDMI profile follows it. Each switch tears the sink down and
            re-creates it, so a pointer merely crossing the outputs must not
            flip the audio.
          '';
        };

        cooldownSeconds = lib.mkOption {
          type = lib.types.numbers.nonnegative;
          default = 2.0;
          description = ''
            Minimum gap between two profile switches, so alternating focus
            cannot rebuild the sink faster than it can settle.
          '';
        };

        outputs = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submodule {
              options = {
                profileName = lib.mkOption {
                  type = lib.types.str;
                  description = "WirePlumber profile name for this output";
                };
                sinkName = lib.mkOption {
                  type = lib.types.str;
                  description = ''
                    PipeWire node name of the sink for this output. The
                    literal `{card}` placeholder is replaced at runtime with
                    the resolved card token (e.g. pci-0000_c6_00.1).
                  '';
                };
              };
            }
          );
          default = {
            "DP-1" = {
              profileName = "output:hdmi-stereo-extra1";
              sinkName = "alsa_output.{card}.hdmi-stereo-extra1";
            };
            "DP-2" = {
              profileName = "output:hdmi-stereo-extra2";
              sinkName = "alsa_output.{card}.hdmi-stereo-extra2";
            };
          };
          description = "Mapping of niri output names to audio profiles and sinks";
        };
      };

      config = lib.mkIf cfg.enable {
        # Bound to the compositor's unit, not graphical-session.target: a
        # display-manager restart / re-login on 2026-12-31 07:24 left
        # graphical-session.target active in systemd's view while its
        # PartOf=graphical-session.target units were stopped with the old
        # session, so smart-audio stayed dead and audio stayed on HDMI 2
        # (DP-1, monitor) while focus was on the TV (DP-2). niri.service is
        # started by every real login (niri-session waits for it) and
        # restarted by niri-drm-healthcheck, so following it starts the router
        # with the compositor and reconnects after every compositor restart.
        systemd.user.services.smart-audio = {
          description = "Smart audio routing based on niri window focus";
          after = [
            "niri.service"
            "pipewire.service"
            "wireplumber.service"
          ];
          partOf = [ "niri.service" ];
          wantedBy = [ "niri.service" ];

          path = [
            pkgs.wireplumber
            pkgs.pipewire
            config.programs.niri.package
          ];

          environment = {
            SMART_AUDIO_DEVICE_NAME = cfg.deviceName;
            SMART_AUDIO_OUTPUTS = builtins.toJSON cfg.outputs;
            SMART_AUDIO_SETTLE_SEC = toString cfg.settleSeconds;
            SMART_AUDIO_COOLDOWN_SEC = toString cfg.cooldownSeconds;
          };

          serviceConfig = {
            Type = "simple";
            ExecStart = lib.getExe smart-audio-daemon;
            Restart = "always";
            # 30s politeness: the daemon's in-process device wait (120s) plus a
            # fast restart loop must not burn start-rate-limit budget while
            # boot-time audio enumeration is still settling (2026-08-31 §f.17).
            RestartSec = "30s";
            MemoryMax = "128M";
          };

          unitConfig = {
            # Widened window (was 5/120s): with the in-process 120s device
            # retry doing the real waiting, a genuine crash-loop now needs 5
            # failures inside 10 min to trip the limit instead of racing the
            # boot enumeration (2026-08-31 §f.47).
            StartLimitBurst = 5;
            StartLimitIntervalSec = 600;
          };
        };
      };
    };
}
