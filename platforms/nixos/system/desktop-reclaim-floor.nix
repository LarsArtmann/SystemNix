{
  config,
  lib,
  ...
}:
{
  options.systemnix.desktopReclaimFloor = lib.mkOption {
    type = lib.types.str;
    readOnly = true;
    default = if config.networking.hostName == "evo-x2" then "6G" else "0";
    description = ''Reclaim floor (memory.low) of the interactive desktop on this host: "6G" on evo-x2, "0" where there is none. The user slices carry it as one shared amount that every unit of the session competes for, so the compositor, the shell and the overlay units claim their share with their own MemoryLow wherever this is not "0": an ancestor's memory.low that is not handed down protects no unit in particular.'';
  };
}
