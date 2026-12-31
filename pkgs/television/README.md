# The television, as SystemNix declares it

The LG 65UP75003LF (webOS 6.5.3) on the desk is a rooted machine of its own. It runs no Nix, so this folder holds
the files that live on it and the script that puts them there:

| File               | Lives on the television at                                        | What it does                                                                                                                                                                                                                                        |
| ------------------ | ----------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `50-systemnix`     | `/var/lib/webosbrew/init.d/50-systemnix`                          | The boot hook the Homebrew Channel's startup script runs at every boot through `run-parts`: DNS to dnsblockd only, the telnet shell limited to evo-x2, SSH with the key only, the authority of dnsblockd put into the database of the set's browser |
| `dnsblockd-ca.pem` | `/var/lib/webosbrew/systemnix/dnsblockd-ca.pem`                   | The certificate authority of dnsblockd on evo-x2: the dashboard and the block page answer HTTPS with certificates minted from it                                                                                                                    |
| `hwid`             | `/var/lib/webosbrew/systemnix/hwid`, `/home/root/.local/bin/hwid` | The `hwid` CLI of hardware-identity, built statically for armv7l by its own flake (`hwidArmv7lStatic` of `pkgs/television.nix`): the fingerprint of the set                                                                                         |
| `btop`, `btop-run` | `/var/lib/webosbrew/systemnix/btop`, `/home/root/.local/bin/btop` | The `btop` resource monitor, built statically for armv7l by the flake (`btop-armv7l-static`, musl, GPU support off), and the launcher on the set's PATH that gives it `LANG=C.UTF-8` (the set has no UTF-8 locale)                                  |
| `profile`          | `/home/root/.profile`                                             | The login profile of the set: puts `/home/root/.local/bin` on the interactive shell's PATH, which `/etc/profile` resets without it                                                                                                                  |
| `host-key.sha256`  | nowhere                                                           | The fingerprint of the television's SSH host key; the script proves it before it sends anything                                                                                                                                                     |
| `apply.sh`         | nowhere (it becomes `bin/television-apply`)                       | Puts the files above on the television, starts the hook the way the boot does and reads every fact back, among them whether the hook ran since the kernel of the set started and the set's fingerprint; `--check` compares only                     |

`pkgs/television.nix` renders them: the hook and the script take the television's address from
`platforms/common/dns-local.nix` (`hostRecords.television`) and the two addresses of evo-x2 and dnsblockd from the
defaults of `networking.local` (`platforms/nixos/system/local-network.nix`).

## Run it

```bash
nix run .#television             # put the files there, start the hook through run-parts, compare
nix run .#television -- --check  # compare only
```

Both exit non-zero on any `DIFF` line. **The set must be awake:** in standby webOS runs no Linux, so neither the Homebrew Channel's SSH daemon nor the hook's `dropbear` runs, and `television-apply` (which never wakes the set) exits `television-apply: no SSH answer from 192.168.1.10` from its host-key scan. Wake it with `nix run .#television-open -- --no-open --timeout 60` ([docs/services/lg-tv.md](../../docs/services/lg-tv.md), "Apply the files") or the remote, then run the check or the apply. The script proves the television's host key first, so a device that takes
the television's address cannot be handed the key. The line `ran this boot` is the proof of the boot: the hook
writes the age of the kernel into `/tmp` of the set when it runs, `/tmp` is empty at every boot, and the script
reads that file back. `television-hook.service` on evo-x2 runs the same comparison every ten minutes
([docs/services/lg-tv.md](../../docs/services/lg-tv.md), "Kept true from evo-x2").

When something does not work, the script says what: a session the set did not run is named with the words that
were sent, a set that cannot be read is named as that (not as facts that read as missing), and the label of a
fingerprint is read whatever its spelling (it is the tool's, not the set's: `sha256 Fingerprint=` from OpenSSL 3.5
on, `SHA256 Fingerprint=` before). Legs 20 to 28 of `tests/test-television-hook-vm.nix` run this script over ssh
against a stand-in of the set: the compare from a difference, the apply, the compare after it, a set that is off,
an apply that fails halfway, one whose hook does not run, and the hwid and btop files put there, read back and
removed again.

## The hook's first line

The hook keeps `#!/bin/sh`, and the build fails on anything else. The stdenv's fixup phase rewrites every shebang
under `$out` into a store path; on the television that path does not exist, so the set's `run-parts` answered
`can't execute ... No such file or directory` at every boot from 2026-12-18 to 2026-12-21, into `/dev/null`, while
a run through `sh <file>` passed. The package restores the line after the fixup phase, refuses a hook that names a
store path, parses it with BusyBox (the shell of the set) and starts it under BusyBox's `run-parts` in an empty
environment before it leaves the builder.

## The two rules of the certificate

`dnsblockd-ca.pem` is the third place of the dnsblockd authority (the other two: the PEM inlined in
`platforms/nixos/system/dns-blocker-config.nix` and the sops secret `dnsblockd_ca_cert`). The script compares it
with this host's trust bundle before every apply and refuses on a difference, so a rotation of the authority in
the tree must come with a new copy here.

## The hwid of the set

The set has no package of its own and runs nothing of the store, so the `hwid` CLI of hardware-identity (on every
computer of the fleet, owner 2026-12-19) arrives as one file: the input's `hwid-armv7l-static` package, linked
statically against musl for 32-bit ARM, named by the three call sites of this package as `hwidArmv7lStatic`. The
script puts it beside the certificate, links it at `/home/root/.local/bin/hwid` on the set's PATH (the fact
`hwid_path`), reads it back by its hash (the fact `hwid`) and runs it on the set alone:
`note hwid the set says fingerprint: <hex>` is the set's fingerprint, a note and not a comparison. The build refuses
a file that is not an ELF of a 32-bit ARM machine, and the legs 25 and 26 run the path against the stand-in with a
file of the tool's shape (the stand-in is no ARM machine and is not asked to run it). What the tool reads on the
set, and its line: [docs/services/lg-tv.md](../../docs/services/lg-tv.md), "The fingerprint of the set".

## btop on the set

The set runs the `btop` resource monitor from `/home/root/.local/bin/btop` (the login profile `/home/root/.profile`
puts that directory on the PATH of an interactive shell; the set's `/etc/profile` resets PATH without it):
`ssh -t root@television.home.lan btop`. The binary is `btop-armv7l-static` of the flake (nixpkgs' btop 1.4.8,
cross-built statically against musl with `-DBTOP_GPU=OFF`: the set has no `/sys/class/drm`, and a GPU-enabled
build prints `opendir: No such file or directory` over the screen at every start), named `btopArmv7lStatic` by the
three call sites of this package. `btop-run` is the launcher the script writes to `/home/root/.local/bin/btop`: it
exports `LANG=C.UTF-8` (the set has no UTF-8 locale and btop refuses to start without one) and execs
`/var/lib/webosbrew/systemnix/btop`. `profile` is the login profile the script writes to `/home/root/.profile`: the
set's `/etc/profile` resets a login shell's PATH to `/mnt/bsppart/bsp/usr/bin:/usr/openssl-1.1/bin:/usr/sbin:/usr/bin:/sbin:/bin`,
which names neither `/home/root/.local/bin` (`btop` and `hwid` were `not found` in an interactive shell on
2026-12-31 while the files were there), so it prepends that directory once. The script reads all three back by their
hashes (facts `btop`, `btop_run` and `profile`) and, on
the set alone, runs the launcher's `--version`. The build refuses a binary that is not an ELF of a 32-bit ARM
machine, as for the hwid; legs 27 and 28 run the path against the stand-in (which is no ARM machine and is not asked
to run it). Read on the set:

```sh
ssh -t root@television.home.lan btop
ssh root@television.home.lan btop --version
```

Runbook: [docs/services/lg-tv.md](../../docs/services/lg-tv.md), "btop".

## Where the browser's trust lives

The browser of the set (`com.webos.app.browser`, an engine that reports Chrome 87) decides through NSS, not through the
system store: it opens `/etc/pki/nssdb` (on the read-only image of the set) and its own database under
`/mnt/lg/cache/webbrowser/chrome/nssdb`, which it unpacks from a tarball of its package and unpacks again when the
version of that tarball changes. From 2026-12-18 to 2026-12-22 the hook mounted a copy of `/etc/ssl/certs` with the
authority over that folder; every fact of the script read `ok` and the browser refused the dashboard the whole time.

Since 2026-12-23 the hook adds the authority to the browser's own database with `certutil`, at every run: nothing is
written while the entry is the certificate this tree carries, a missing one is added and one of another certificate
(a rotation) is replaced, and a certificate the hook cannot read leaves the database alone. The script reads the
entry's fingerprint back as its fact `browser ca`; a set whose browser made no database yet is no difference (the
hook adds the entry after that first start). `tests/test-television-hook-vm.nix` runs the hook on a stand-in of the
set (an empty database at that path, BusyBox's `sh` and `run-parts`, the real `certutil`) and reads what it wrote
after each of six situations. What no test can show is the browser of the set trusting the entry: that is read from
the access log of the site after a start of the browser
([docs/services/lg-tv.md](../../docs/services/lg-tv.md), "The certificate of the dashboard").

The set's second browser, WebOS Chromium (`io.github.sarahahzub.chromium`), opens no store of its home: its build
reads the system database alone, which the jail of an app does not show, and a store under `$HOME/.pki/nssdb` not
at all (2026-12-24). The same code opens a store where `--neva-certificates-path` names one. So the hook keeps the
authority in a store under that browser's data directory (`data/.pki/nssdb`: made where it does not exist, the entry
added or replaced as for the first browser, the files given to the owner of the data directory) and writes the flags
file of its launcher at every run, in the app's directory (`browser.flags` there lasts over a restart of the set;
an update of the app replaces it) and in `/tmp`: that flag and the parameter `browserFlags` of this package, by
default its loopback debugging port.
`television-apply` reads `browser2 ca`, `browser2 flags` and `browser2 version`; a set without that browser is no
difference. The same VM test runs those situations (legs 10 to 15). The browser itself is installed by hand;
nothing here installs it. Runbook: [docs/services/lg-tv.md](../../docs/services/lg-tv.md), "WebOS Chromium".

## Undo

Nothing of this lives on a partition of its own. On the television:

```sh
rm /var/lib/webosbrew/init.d/50-systemnix          # the next boot runs without the hook
rm -r /var/lib/webosbrew/systemnix                 # the certificate, the hwid CLI and btop
rm /home/root/.local/bin/btop /home/root/.local/bin/hwid  # the launchers on the set's PATH
rm /home/root/.profile                            # the login profile that puts that directory on PATH
certutil -D -d sql:/mnt/lg/cache/webbrowser/chrome/nssdb -n dnsblockd-CA   # the browser's database without the entry
iptables -F SYSTEMNIX_OUT; iptables -F SYSTEMNIX_IN  # right now: DNS and the telnet shell are open again
```

The root access itself comes from the Homebrew Channel; its own application removes it. Runbook:
[docs/services/lg-tv.md](../../docs/services/lg-tv.md).
