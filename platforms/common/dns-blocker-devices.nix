# dnsblockd device registry + owners — single source of truth
#
# Consumed by BOTH resolvers: evo-x2 (platforms/nixos/system/
# dns-blocker-config.nix) and rpi3-dns (platforms/nixos/rpi3/default.nix).
# rpi3-dns carried NO registry until 2026-12-15, so every client showed as
# "unconfigured" on its block pages during failover; hoisting the registry
# here keeps the two hosts from drifting apart again.
#
# Evidence discipline (dnsblockd attribution): every identity below carries
# its confirmation status. The VRRP virtualIP (.53) and the block IPs
# (.200 evo-x2 / piIP rpi3) are NOT devices.
let
  dnsLocal = import ./dns-local.nix;
in
{
  devices = [
    {
      id = "evo-x2";
      name = "evo-x2 (this host)";
      ips = [ "192.168.1.150" ];
    }
    {
      id = "rpi3-dns";
      name = "Raspberry Pi 3 (DNS failover)";
      ips = [ "192.168.1.151" ];
    }
    {
      id = "lan-router";
      name = "LAN Router / Gateway";
      ips = [ "192.168.1.1" ];
    }
    {
      # Identity CONFIRMED by owner 2026-10-04: .62 is Lars's MacBook
      # Air. The 2026-09-30 ARP inventory guessed "LG TV SSCR2" by
      # elimination — but that TV is evo-x2's DP-2 monitor (niri
      # outputs), and the Realtek NIC (00:e0:4c:…) is the Mac's USB
      # ethernet adapter.
      id = "macbook";
      name = "MacBook Air";
      ips = [
        "192.168.1.62"
        # Wi-Fi (roaming) candidate: private Apple MAC 2e:fd:a5:91:47:c8
        # seen at .22 SIMULTANEOUSLY in rpi3-dns's and evo-x2's ARP tables
        # on 2026-12-15 while the MacBook was live on rpi3's block page —
        # identity by elimination (only randomized-MAC host on the LAN),
        # owner confirmation PENDING (TODO_LIST row "MacBook Wi-Fi IP").
        # Drop or confirm at the next glance at `ip neigh`.
        "192.168.1.22"
      ];
    }
    {
      # The second x86 box (2026-12-10). Its address is the one both
      # resolvers publish for it (dns-local.nix hostRecords).
      id = "kaby";
      name = "kaby (home server)";
      ips = [ dnsLocal.hostRecords.kaby ];
    }
    {
      # The Latitude E5450 laptop (2026-12-11). Its address is the lease
      # the router hands it, published as its record (dns-local.nix
      # hostRecords).
      id = "broadwell";
      name = "broadwell (laptop)";
      ips = [ dnsLocal.hostRecords.broadwell ];
    }
  ];

  users = [
    {
      name = "Lars";
      devices = [
        "evo-x2"
        "macbook"
      ];
    }
  ];
}
