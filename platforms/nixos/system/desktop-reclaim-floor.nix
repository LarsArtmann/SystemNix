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
    description = ''Reclaim floor (memory.low) of the interactive desktop on this host: "6G" on evo-x2, "0" where there is none. The user slices take it whole. The compositor, the shell and the overlay units set their own MemoryLow only where it is not "0", because memory.low protects nothing but the pages charged to its own cgroup: an ancestor's floor caps a unit's floor and never stands in for it.'';
  };
}
