# PipeWire audio server with ALSA/Pulse/JACK support
_: {
  flake.nixosModules.audio =
    {
      config,
      lib,
      ...
    }:
    let
      cfg = config.services.audio-config;
    in
    {
      options.services.audio-config = {
        enable = lib.mkEnableOption "PipeWire audio with ALSA/Pulse/JACK support";
      };

      config = lib.mkIf cfg.enable {
        # Enable sound with pipewire
        services.pipewire = {
          enable = true;
          alsa.enable = true;
          alsa.support32Bit = true;
          pulse.enable = true;
          # JACK audio support for professional audio applications
          # Provides low-latency audio processing and audio app interconnection
          jack.enable = true;

          # NO static WirePlumber profile-priority rules here (the old
          # "51-hdmi-monitor-priority" block was removed 2026-09-19): it was
          # doubly dead/fighting — (1) its `device.name` match pinned the
          # pre-crash PCI address `alsa_card.pci-0000_c5_00.1`, which became
          # `c6` in the 2026-08-31 post-crash renumber, so the rule matched
          # NOTHING since then; (2) with `device.restore-profile = false`, any
          # future match would re-apply the priorities on every device event
          # and fight smart-audio (services.smart-audio), which is the SOLE
          # HDMI profile router: it resolves the card by NAME at runtime and
          # switches profiles on focus, with a settle window and cooldown
          # since 2026-12-03 because every switch tears the sink down.
          # Profile state restoration stays at the WirePlumber default
          # (restore-profile on), which re-applies the last choice on device
          # events instead of a static priority.
        };

        # Pulseaudio disabled (conflicts with pipewire)
        services.pulseaudio.enable = false;

        # Realtime scheduling for audio
        security.rtkit.enable = true;

        # PipeWire's module-rt asks rtkit-daemon for RT. With autologin the
        # user manager starts in the same ~150 ms as rtkit-daemon (both are
        # ordered after dbus), so on some boots the request lands before the
        # daemon owns its bus name and every audio thread stays SCHED_NORMAL
        # with no error logged (2026-12-02 14:42 boot; the Dec 01 boot, where
        # PipeWire started 10 s after rtkit, got RT). Two guards: order the
        # user manager after rtkit, and give it the rlimit that is the
        # fallback module-rt uses when rtkit is unreachable.
        #
        # overrideStrategy = "asDropin" is NOT optional (2026-12-12): without
        # it NixOS writes a FULL user@<uid>.service that shadows the
        # user@.service template and carries no ExecStart, so systemd refuses
        # the unit ("Service has no ExecStart="), logind cannot start the
        # user manager, and SDDM cannot create a session — the desktop
        # silently disappears on the boot after such a deploy.
        systemd.services."user@${toString config.users.users.${config.users.primaryUser}.uid}" = {
          overrideStrategy = "asDropin";
          after = [ "rtkit-daemon.service" ];
          wants = [ "rtkit-daemon.service" ];
          serviceConfig = {
            LimitRTPRIO = 95;
            LimitNICE = -19;
            LimitMEMLOCK = "infinity";
          };
        };
      };
    };
}
