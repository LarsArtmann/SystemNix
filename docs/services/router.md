# ISP gateway (Compal DMC7002KLG) — Agent Notes

> The cable modem/router at `192.168.1.1` (Vodafone Station, DOCSIS 3.0, FW 2.9.13).
> Full audit: `docs/reviews/2026-10-29_19-40_router-configuration-review.md`; plan:
> `docs/planning/2026-10-29_22-18_SUPERB-4g-failover-then-openwrt-pareto-plan.md`.

> **Research note 2026-12-20 (community sources, none confirmed on the unit):** the model number `DMC7002KLG` is
> documented publicly as the **Pace / ARRIS** media box of Liberty Global's Horizon platform (Wi-Fi Alliance
> certificate WFA55726 names "Liberty Global DMC7002KLG"; the ARRIS open-source release `DMC7002KLG_3.1.14.tgz` says
> its boxes "also contain the docsis cable modem"; the LAN MAC prefix `44:aa:f5` is ARRIS / Commscope), so the maker is
> not settled and the box is a set-top box with a modem and a router, not a plain router. A community teardown
> (`github.com/mrquincle/horizon`) lists an Intel Atom CE media processor, a TI Puma 5 cable modem part, a Celeno
> Wi-Fi chip (Linux 2.6.21), a hard disk that holds recordings only, and a main-board header labelled `UART` whose
> data rate nobody has decoded. The known command-injection advisories (CVE-2019-13025, CVE-2019-17499, the
> SEARCH-LAB 2016 batch) are for Compal's CH7465LG and its `xml/setter.xml` ping and traceroute API; no report
> exists for this `*.asp` + `/goform/` firmware, so FW 2.9.13 is untested.

## Inventory

|         |                                                                                                                                                                                                    |
| ------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Model   | Compal **DMC7002KLG** (Vodafone Station v2 class), FW **2.9.13**, DOCSIS 3.0 8x4, BPI+                                                                                                             |
| Address | `192.168.1.1/24` (static LAN; repo pins this — `local-network.nix` feeds the collection wifi-failover module's `gateway` option)                                                                   |
| Admin   | HTTP only (no TLS listener), realm `Horizon`, user `admin`. **Password rotated 2026-10-30** — value in `~/.config/router-credentials/gateway-admin.txt` (0600, off-repo; move to password manager) |
| WAN     | DHCP from ISP, public `89.65.239.240/22`, lease 7d                                                                                                                                                 |
| Radios  | 5 GHz SSID `UPC504705697` (7 clients) + 2.4 GHz `UPC244705697`, WPA2, DFS ch 52 on 5 GHz                                                                                                           |

## State after the 2026-10-30 hardening session

| Setting             | Before                                         | After                                                    | Verification                             |
| ------------------- | ---------------------------------------------- | -------------------------------------------------------- | ---------------------------------------- |
| DHCP pool           | `.10` size 244 (`.10–.253`)                    | `.10` size **43** (`.10–.52`)                            | BasicLAN.asp read-back `value=43`        |
| DHCP DNS1/DNS2      | `193.47.158.254/.255` (Vodafone)               | **unchangeable — fields are firmware-inert** (see traps) | 3 value classes tested, all ignored      |
| WPS 2.4 GHz         | Enable 1                                       | **Enable 0**                                             | page JSON blob `"WPS":{...,"Enable":"0"` |
| WPS 5 GHz           | Enable 1                                       | **Enable 0**                                             | same, on the 5 GHz page                  |
| Port scan detection | off                                            | **on**                                                   | `cbPortScanDetection checked`            |
| Admin password      | `admin/admin`                                  | 24-char random (stored off-repo)                         | old auth → 401, new → 200                |
| Firewall            | on, WAN Blocking on, no forwards/DMZ, UPnP off | unchanged (kept)                                         | AdvancedFirewall.asp                     |

- **Why pool 43, not the plan's 90:** the lease table proves **hash-style (scattered) allocation** (`.16 .29 .62 .122 .136 .161 .218 .241` — never sequential), so a `.10–.99` pool can hand `.53` (the dnsblockd VRRP virtual IP) to ANY new client, not just the 44th. `.10–.52` excludes `.53/.100/.150/.151/.200` structurally. The plan §7.1's "keeps .53 free" claim is only true at size ≤43 — plan erratum, recorded here.
- Existing out-of-pool leases (`.62 .122 .161 .191`…) are honored on renew (standard DHCP REQUEST-ACK) and churn into `.10–.52` as clients re-DISCOVER. New leases already land in-pool (`.34 .45` observed).
- **D4 (clients resolve via dnsblockd) is NOT deliverable via this device** — see traps. It lands at T2 when the CPE's DHCP (writable DNS fields) serves the house.

## Traps (all discovered live 2026-10-30)

1. **goform write contract — POST EVERY form field including selects.** The server answers `200 + "Error converting one or more entries"` when ANY form control is missing from the POST — e.g. `BasicLAN.asp` needs the hidden-in-plain-sight select `BasicLANDHCPServer=1` even though it never changes. Enumerate `<input|select|textarea>` on the page and post the complete set.
2. **curl POSTs need a PREEMPTIVE `Authorization: Basic …` header** (`-H`). Plain `-u` reliably 401s on POSTs (fine on GETs).
3. **The LAN DNS fields are decorative on FW 2.9.13.** `BasicLANDNSServer1/2` are accepted (302) and silently ignored — private AND public test values never applied. DNS-to-clients is ISP/TR-069-managed. Do not re-attempt; D4 rides the CPE at T2.
4. **Some pages need an action-enum field the JS sets on save**: WPS forms require `Wireless{24GHz,5GHz}WPSApplyAction=3` (from `wireless*SaveAction()`).
5. **Config backup download (`/goform/SystemBackup`) is curl-hostile** — 8 variants (urlencoded/multipart/browser-faithful python/hidden fields/UA) all fail; multipart reaches the parser but errors. The owner's browser presumably works: click Backup on `SystemBackup.asp` (optional 6–12 char encryption password) and store the file off-repo. Rollback insurance today = the cached page set (`/data/backups/router-audit-2026-10-29/`) + the before/after table above.
6. **`verifyMinMax` lives in `util.js:437`** — it CLAMPS (`parseInt<min → min; >max → max`), it does not reject. Pool min 1, max `254 - start_octet`; lease min 30 s.
7. **State hides in per-page JSON blobs** (`var wifi24G = {…}`) — the WPS/security current values are read from the blob, not from `selected` attributes (selects render unselected; JS applies blob state).
8. The 2.4 GHz WPS page's blob contains a SECOND WPS object (`Enable:1`) belonging to the inactive guest-SSID slot (`SSID "---"`) — inert, no broadcast. Not an exposure.
9. **ISP TR-069 can silently revert anything here** (WPS, DNS, pool). There is no local drift detection yet — queued (todo/services.md). Re-check the after-table above if a "fixed" setting misbehaves.

## Operational runbook

- Pages: `Status{System,Basic,Upstream,Downstream,MtaStatus,Ping,Traceroute}.asp`, `Basic{Internet,LAN,DHCP,HomeNetwork}.asp`, `Advanced{Options,Firewall,IPFilters,MACFilters,PortFilters,PortTriggers,Forwarding,DMZHost}.asp`, `Wireless{24GHz,5GHz}{Radio,Security,AccessControl,WPS,Advanced}.asp`, `System{Password,Backup,Restore,FactoryDefault,LocalLog,RemoteLogging}.asp`. No bridge/modem-mode page exists (24-page census).
- Lease table: `BasicDHCP.asp`. Syslog: `SystemLocalLog.asp`.
- Changing the admin password: `SystemPassword.asp` → `/goform/SystemPassword` fields `OldPassword`, `Password`, `PasswordReEnter` (+ `SelectLanguage`, `LogoutApplyAction=` empty). Store the new value FIRST (see `~/.cache/router-review/exec/gw-f44.sh` for the working pattern).
- **PSK rotation (pending, owner window):** `Wireless{24GHz,5GHz}Security.asp` — the form requires the passphrase round-tripped (`Wireless*SecurityWPAPPassphrase/Retype`). **Correction 2026-12-13: the current PSK IS served by the page**, not in the form but in the page's status blob: `var wifi24G = {...}` holds `results.WIFIInterface.1.AccessPoint.SSID` and `.Security.KeyPassphrase` (interface 2 and `wifi5G` for the 5 GHz band; both keys are 8 characters and differ). The form field is empty, which is all the 2026-10-30 reading saw. A rotation therefore needs no typed passphrase, and **the cached page set of that audit holds both keys in clear**: `/data/backups/router-audit-2026-10-29/router-review-cache-20261030-0412.tar.gz` (0600 since 2026-12-13 and its directory 0700; both were world-readable before). That blob joined the Shelly plug to the 2.4 GHz network on 2026-12-13 ([home-assistant.md](./home-assistant.md), "the plug's Wi-Fi key"). Merge a rotation with the AES-only change: `Wireless*SecurityWPAPEncryption` value `1` = AES (0 TKIP, 2 TKIP+AES), `WPAPAuth` 1 = WPA2.
- The device **does not reboot** for pool/DHCP/WPS changes (runtime apply; uptime carried over). `showRebootAlert()` on DNS edits is aspirational — DNS never applies (trap 3).
- **The admin page did not answer from evo-x2 on 2026-12-13** (11:05: ports 80 and 443 time out, 8080 refuses; the WAN through the same gateway answers): cause not investigated. The port-scan detection switched on in the hardening table is a candidate, because agents probe this address. A probe from another LAN host tells a host-specific block from a dead admin server before anyone reboots the gateway. Probe done 2026-12-19 21:30 to 22:00: **not a block of evo-x2 alone.** rpi3-dns gets the same answer (`curl` to `192.168.1.1:80` and to `192.168.100.1:80`: connect timeout), and from evo-x2 all 65535 TCP ports of `192.168.1.1` read closed or filtered (an RST on 23, 161 and 49501, no answer elsewhere; 80 was open on 2026-10-29, before port scan detection was switched on). `192.168.100.1` answers ping and accepted one TCP connect on port 80 at 21:49, then none. The gateway still routes (public address `89.65.239.240` confirmed), so the settings table above, the WPS state and the rotated password are unverified since 2026-12-13. The second Compal device of the open identify row (MAC `44:aa:f5:eb:f6:b7`, once at `.16`) now leases `192.168.1.21` and takes TCP connections on 49501 (an embedded HTTP server: `OPTIONS` draws a GoAhead-style 501 page, every path tried a 404) and 49601 (connects, closes on any input); it gives no SSDP answer and every probed UDP port is silent. It is not the 4G CPE, which is unplugged ([4g-cpe.md](./4g-cpe.md)). Re-checked 2026-12-19 23:45 for a root test the owner asked for: broadwell gets the same silence, the public address (which the gateway's WAN MAC answers ARP for) refuses 80, 443 and 8080, UDP 1900 is closed and every other UDP port stays silent, so no admin endpoint was reachable to test; that test waits for a power-cycle of the gateway.
- **A root test is armed for the next power-cycle (2026-12-20):** the transient user unit `router-root-test.service` on evo-x2 polls the admin page every 20 s for 24 h and, once it answers, logs in with the stored password and posts benign marker payloads to the ping and traceroute forms only (`/home/lars/.cache/router-check/root-test.py`, proven against a vulnerable and a fixed mock by `selftest.sh` in the same directory; callback listener on port 8797). Verdict and log: `~/.cache/router-check/root-test/verdict.txt` and `log.txt`. The unit dies with the user manager, so a deploy restarts it out: read `systemctl --user is-active router-root-test` before relying on it.
