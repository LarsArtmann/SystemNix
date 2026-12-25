# What the tree knows about the owner's television that is neither its address (`hostRecords.television` of
# dns-local.nix) nor a secret. One record, read by the package that talks to the set and by the house.
{
  # The hardware address a magic packet names to wake it: the address of its Wi-Fi interface (read on the set as
  # wlan0 on 2026-12-20; its Ethernet interface is not the one it wakes on).
  mac = "dc:03:98:77:85:f8";
}
