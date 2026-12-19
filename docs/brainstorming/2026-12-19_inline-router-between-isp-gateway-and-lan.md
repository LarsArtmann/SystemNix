# Inline router between the ISP gateway and the LAN

> Brainstorm of 2026-12-19 (HEAD `0c5377d6b`). Status: proposal, owner decision open.
> It removes the 4G CPE from the router role of the 2026-10-29 plan. The plan header and its rows in the todo library still describe the old architecture.

## 1. Request and rulings

The owner does not trust the ISP gateway (the Compal DMC7002KLG, a Vodafone Station, at `192.168.1.1`) and wants a cheap firewall and router between it and the home network.

Rulings of the owner, 2026-12-19:

- **A 100 Mbps router is unacceptable.** That removes the 4G CPE from the router role. Its MT7628AN SoC has Fast Ethernet ports (100 Mbps; a datasheet fact, not measured here).
- **Port layouts compared:** four 10GBASE-T RJ45 ports against SFP+ cages. Answer of this note: SFP+.

## 2. What exists

- The gateway was hardened on 2026-10-30: no forwards, no DMZ, UPnP off, WAN blocking on. Its LAN DNS fields are firmware-inert, and the ISP's TR-069 can revert any setting (`docs/services/router.md`).
- The ratified plan of 2026-10-29 makes the 4G CPE the house router (tier T2). T2 has waited since 2026-10-30 on owner answers (Wi-Fi path, SIM), and its throughput gate C06 never ran (`docs/planning/2026-10-29_22-18_SUPERB-4g-failover-then-openwrt-pareto-plan.md`, `docs/services/4g-cpe.md`).
- The 100 Mbps ruling supersedes that architecture for the router role. Not edited in this session: the plan header, the T2 rows in `docs/todo/services.md`, and the header line of `docs/services/4g-cpe.md`.

## 3. Options

| Option                                                                                        | Purchase cost               | Idle power and cost per year       | Verdict                                                                                |
| --------------------------------------------------------------------------------------------- | --------------------------- | ---------------------------------- | -------------------------------------------------------------------------------------- |
| 4G CPE on OpenWrt (the plan's T2)                                                             | none                        | about 5 W                          | Removed from the router role by the ruling; still a candidate as an LTE uplink         |
| Fanless x86 box (used thin client, or an N100 or N305 appliance) as a NixOS host in the flake | EUR 50 to 300, by CPU class | 6 to 10 W, about 77 PLN            | Recommended: declarative, same audits and deploys as the other hosts                   |
| `kaby` plus a PCIe Intel NIC                                                                  | about EUR 25                | roughly 30 to 45 W, 290 to 434 PLN | Cheapest to buy, dearest to run; a gaming PC as the single point of failure of the LAN |

Power and price figures are estimates. The electricity price is the Home Assistant default of 1.10 PLN per kWh (`docs/DOMAIN_LANGUAGE.md`).

## 4. SFP+ or 10GBASE-T

SFP+.

| Aspect         | Four 10GBASE-T RJ45 ports                  | SFP+ cages                                                                         |
| -------------- | ------------------------------------------ | ---------------------------------------------------------------------------------- |
| NIC price      | several times more per port                | about EUR 35 to 45 delivered for a used dual-port card                             |
| Power and heat | roughly 2.5 to 5 W per port, needs airflow | near zero with a DAC, about 1 W with an optic                                      |
| Cabling        | Cat6a, no modules                          | DAC to the switch, fibre for long runs, RJ45 modules where copper is needed        |
| Limit          | none in an all-copper network              | a cage needs a module to talk to an RJ45 device, and a DAC needs SFP+ at both ends |

## 5. What sizes the box

- **The internet path is capped by the gateway.** It is a DOCSIS 3.0 8x4 modem, about 400 Mbps down by channel arithmetic (an estimate; the subscription tier is not recorded in the tree).
- **10G only pays for traffic that crosses the router.** The LAN is one flat `192.168.1.0/24`, so host-to-host traffic is switched and never routed. The router's throughput matters once the LAN is split into VLANs.
- **Port speed is not routing speed.** Rule of thumb, not measured here: a Celeron J4105 routes about 1 Gbps, an N100 several, and 10 Gbps of NAT needs an N305 or Ryzen-class CPU with Linux flow offload.

## 6. Proposed layout

- **Ports:** two SFP+ and four 2.5G RJ45. The gateway goes on an RJ45 port, the LAN uplink is a DAC to the switch, the access point and management use RJ45.
- **Addressing:** the gateway keeps the DOCSIS role. Its LAN moves to a transit subnet, the house keeps `192.168.1.0/24`, and the new router takes `192.168.1.1`, so no static host changes. DHCP moves to the router, which can advertise the dnsblockd addresses (the gateway cannot).
- **Wi-Fi:** the gateway's radios end up on the WAN side of the router, so trusted Wi-Fi needs an access point behind it (about EUR 30 to 60).
- **What it buys:** inbound traffic from the gateway, its remote management and its Wi-Fi clients is filtered by a device this repository configures.
- **What it does not buy:** the gateway still sees every outbound flow (hiding that is a VPN), and the `wlan0` hotspot failover of evo-x2 moves the default route of that one host onto the phone's network, past both routers.
- **Deploying:** a router is the one host whose bad deploy cuts the whole house off. Switch with the `test` action plus an automatic rollback, with console access within reach.

## 7. NIC shortlist (eBay.de, 2026-12-19, prices as listed)

| Listing                                         | Delivered  | Chip and Linux driver      | Verdict                                                                                                        |
| ----------------------------------------------- | ---------- | -------------------------- | -------------------------------------------------------------------------------------------------------------- |
| Fujitsu D2755-A11 LP, two SFP+ modules included | EUR 38.99  | Intel 82599ES, `ixgbe`     | **Pick.** Cheapest complete low-profile card from a German seller, on the most mature 10G driver               |
| Mellanox ConnectX-3 Pro MCX312B-XCCT (China)    | EUR 38.62  | ConnectX-3 Pro, `mlx4_en`  | Same price, newer chip, PCIe 3.0, takes any cable; usually full-height, possibly InfiniBand firmware to switch |
| Intel X520-DA2 (China)                          | EUR 34.00  | 82599, `ixgbe`             | Same chip as the Fujitsu, usually full-height, no modules                                                      |
| Intel X710-DA2 (China)                          | EUR 69.88  | X710, `i40e`               | The modern Intel option                                                                                        |
| Huawei SP310 LP                                 | EUR 44.99  | Intel 82599, `ixgbe`       | Dropped: the same chip as the Fujitsu, EUR 6 more, no modules                                                  |
| Mellanox ConnectX-4 Lx, AOC-S25G-M2S            | EUR 103.22 | ConnectX-4 Lx, `mlx5_core` | Only for the newest driver                                                                                     |

- **Optics:** 82599 cards refuse non-Intel optical modules by default. The `ixgbe` module option `allow_unsupported_sfp=1` overrides it (the option name is from the driver source as known to the author, not re-read here). DACs are fine.
- **On arrival:** `lspci -nn` should show `8086:10fb` for an 82599 card.
- **Cables:** two passive DACs at about EUR 10 to 15 each. The modules bundled with the Fujitsu are probably SR optics (read from the listing, not confirmed).
- **Four SFP+ ports:** only for several separate 10G links. Silicom quad 82599 LP at EUR 96.99 to 109.90 delivered, or Dell Silicom quad X710 at EUR 99. A router needs two ports; zones travel as VLAN trunks.
- **Case fit:** check the low-profile bracket and the card length against the riser.
- **Appliance:** a box with SFP+ built in needs none of this.

| Skip                                                                                        | Reason                                                                                                                         |
| ------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------ |
| HP 546FLR-SFP+, HPE 530FLR-SFP+, HP 631FLR-SFP28, the OCP X520-DA1 and X527-DA4, Dell 165T0 | Mezzanine cards for ProLiant, OCP or PowerEdge slots (FLR and mezzanine are in the listing names); they do not fit a PCIe slot |
| Fujitsu OCE10102, IBM 2B93, HPE 562SFP+                                                     | Older server adapters on the legacy Emulex `be2net` side (by part-number family, not checked against vendor specs)             |
| Dell 57810S, QLogic QL41132HLCU                                                             | Broadcom `bnx2x` family (by part number); workable, but not chosen for an edge router while Intel costs the same               |
| Realtek RTL8127 SFP+                                                                        | Recent silicon with new in-kernel support                                                                                      |
| ConnectX-2 MNPA19-XTR at EUR 75                                                             | Listed from China at EUR 12 to 49; single port                                                                                 |
| Every 25G and 100G card                                                                     | The gateway line never fills them                                                                                              |

## 8. Evidence

| Claim                                                                             | Source                                                                                                                                                                   |
| --------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Gateway model, DOCSIS class, address, hardening state                             | `docs/services/router.md`                                                                                                                                                |
| CPE hardware, plan state, blocked owner answers                                   | `docs/services/4g-cpe.md`, the plan header, `docs/todo/services.md`                                                                                                      |
| `eno1` of evo-x2 negotiated 2.5 Gbps; evo-x2 has no global IPv6 address           | Live reads on evo-x2, 2026-12-19                                                                                                                                         |
| No switch model in the tree                                                       | Search of `docs/` for SFP, 10G and switch names, 2026-12-19                                                                                                              |
| The Huawei SP310 is an 82599 card driven by `ixgbe`                               | TrueNAS forum thread 69090 (2026-11-24): the owner names the 82599 chip, a moderator names `ixgbe`; a web lookup read the same in Huawei's user guide (not re-read here) |
| 82599 cards reject unsupported SFP+ modules                                       | Red Hat knowledge base 275333 (the fix is behind the subscription)                                                                                                       |
| Prices                                                                            | eBay.de search for `SFP+ nic`, 2026-12-19                                                                                                                                |
| Power figures, routing classes, the DOCSIS ceiling, mezzanine and driver families | Estimates and general knowledge, not measured or looked up here                                                                                                          |

A first version of this note took the Huawei SP310 for an X710-class card. The lookup above corrected it before any purchase.

## 9. Open owner questions

1. Which switch sits in front of evo-x2? Its link runs at 2.5 Gbps and the tree does not name the model. An RJ45-only switch makes the LAN uplink a 2.5G RJ45 port, and the SFP+ cages wait for a later switch.
2. What is the subscription tier and the measured line speed, and does the ISP hand out a DOCSIS 3.1 station?
3. Does the LAN stay flat, or is it split into VLANs (IoT, servers, guest)?
4. Appliance with SFP+ built in, or an own build with a NIC from the shortlist? NixOS host in the flake, or OPNsense?
5. Does the gateway have a bridge or modem mode on firmware 2.9.13? If not: double NAT, with the gateway's DMZ host set to the router's WAN address.
6. What remains of the 2026-10-29 plan: the CPE as the LTE uplink of the new router (needs the SIM answer), or nothing?

## 10. Steps once decided

1. Buy the box and the NIC; check bracket and card length.
2. Add a `router` host to the flake with a deploy that switches with rollback, and run its checks from a clean worktree.
3. Update the 2026-10-29 plan header, its T2 rows and the CPE runbook header.
4. Cut over in a booked window with the minute-by-minute shape and the rollback ladder of the plan's section 7.

## 11. Switch shortlist checked (2026-12-19, evening)

Evidence for open question 1 and an appliance for question 4. Four Bargain Hardware listings, read from the pasted pages and the vendors' datasheets. Power cost at 1.10 PLN per kWh and about 4.3 PLN per EUR; the per-year and three-year figures are estimates from the typical wattage, not measurements.

- **No listed switch has a 2.5G RJ-45 port.** The Arista 7010T-48 is 10/100/1000 (its datasheet), the Arista 7050TX-64 is 100Mb/1Gb/10G (the 7050T datasheet) and the Dell S3048-ON is 1000BASE-T (Dell spec sheet). The 2.5 Gbps `eno1` link of evo-x2 falls to 1 Gbps on each of them unless the host gets an SFP+ or 10GBASE-T NIC.
- **EMC Mellanox SX6790, EUR 102.94:** an InfiniBand FDR switch (SwitchX-2, 36 QSFP). The SX67X0 hardware manual: externally managed systems "come without the CPU and management ports and are managed using firmware tools". No VLAN, LACP or counter reads. Not a LAN switch.
- **Dell S3048-ON, EUR 117.64:** 48x 1G, 4x SFP+, OS9 (OS10 optional). Dell spec sheet: typical 65 W, maximum 87 W, under 36 dBA. About 630 PLN a year. Three-year warranty, 7 in stock.
- **Arista 7010T-48, EUR 147.05:** 48x 1G, 4x SFP+, EOS. Datasheet: typical 52 W, maximum 65 W. About 500 PLN a year. 90-day warranty, 1 in stock.
- **Arista 7050TX-64-R, EUR 183.81:** 48x 1/10GBASE-T, 4x QSFP+. Forum readings at the wall: 195 W idle on the same-ASIC 7050TX-72Q, 180 W with the fans at 30% (ServeTheHome power thread, page 3). About 1,700 PLN a year.
- **Arista 7050QX-32S, from EUR 367.62:** 91 W idle (same thread), 150 W typical (datasheet). QSFP+ only, so RJ-45 devices need a second switch.
- **Three-year cost, purchase plus power:** 7010T-48 about EUR 500, S3048-ON about EUR 560, 7050TX-64 about EUR 1,400.
- **New low-power alternative:** MikroTik CRS326-24G-2S+RM, 24x 1G, 2x SFP+, SwOS or RouterOS, 24 W maximum (datasheet). Fewer ports. The CRS326-4C+20G+2Q+RM (20x 2.5G, 4x SFP+, 2x QSFP+) lists from EUR 840 at idealo (November 2026), so it is no bargain.
- **Router appliance:** MikroTik RB5009UG+S+IN, 7x 1G, 1x 2.5G, 1x 10G SFP+, RouterOS v7, 14 W without attachments and 25 W maximum (datasheet), from EUR 182 at idealo (December 2026). One SFP+ cage, where the proposed layout has two, and RouterOS is not a host of the flake.
- Datasheet copies: `~/.cache/switch-compare/` on the host of the session.
- **Arista licences (7010T-48, 7050TX-64, 7050QX):** the datasheets list OSPF, BGP, ISIS, PIM and NAT as the paid Enhanced L3 licence and VXLAN as the Virtualization licence. Arista's licensing topic calls the system honour-based: "all available features on the platform will work without a license key being applied", except MACsec. What a second-hand buyer lacks, by forum statements read as snippets: support and EOS downloads, so no newer EOS and no fixes; and on newer EOS a licence key for third-party optical modules (`service unsupported-transceiver`), issued only by an Arista account manager. Passive direct-attach copper cables are accepted without it.
- **Dell S3048-ON with OS9:** the OS 9.14 configuration guide names only the EULA, no licence key. OS10 is different: a downloaded image carries a 120-day trial, and without a perpetual licence bound to the service tag one must "avoid the OS10 device rebooting every 72 hours" (OS10 Enterprise Edition User Guide 10.4.2). OS10 would have to be bought.
- **Mellanox SX6790:** no operating system, so no licence and no management.
- **MikroTik:** "MikroTik hardware that runs RouterOS comes with a license preinstalled"; licences never expire and "include unlimited software upgrades" (RouterOS manual). **OPNsense:** community edition under the BSD 2-clause licence; the Business Edition is optional.
- Pages that did not render, read as DDG snippets: Arista's licensing topic (`arista.my.site.com`) and `networkengineering.stackexchange.com` (403).
