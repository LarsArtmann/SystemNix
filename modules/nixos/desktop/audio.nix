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
          # future match would re-apply the priorities on every device event.
          # smart-audio (the former focus-driven profile router) was DISABLED
          # 2026-12-03: its switches tore down the HDMI sink on every focus
          # change (audible dropouts while gaming on the TV). The HDMI profile
          # is now static (hdmi-stereo-extra2, the DP-2 TV sink), kept by
          # WirePlumber's default restore-profile on device events. Manual
          # monitor-audio flips stay possible via `wpctl set-profile`.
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
        # PipeWire started 10 s after rtkit, got RT). An rlimit on the user
        # manager is the fallback module-rt uses when rtkit is unreachable.
        systemd.services."user@${toString config.users.users.${config.users.primaryUser}.uid}".serviceConfig = {
          LimitRTPRIO = 95;
          LimitNICE = -19;
          LimitMEMLOCK = "infinity";
        };
      };
    };
}
