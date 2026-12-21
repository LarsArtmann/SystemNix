# The television, as SystemNix declares it

The LG 65UP75003LF (webOS 6.5.3) on the desk is a rooted machine of its own. It runs no Nix, so this folder holds
the three files that live on it and the script that puts them there:

| File               | Lives on the television at                                      | What it does                                                                                                                                                     |
| ------------------ | --------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `50-systemnix`     | `/var/lib/webosbrew/init.d/50-systemnix`                        | The boot hook the Homebrew Channel's startup script runs at every boot through `run-parts`: DNS to dnsblockd only, the telnet shell limited to evo-x2, SSH with the key only, the dnsblockd authority mounted into the trust store |
| `dnsblockd-ca.pem` | `/var/lib/webosbrew/systemnix/dnsblockd-ca.pem`                 | The certificate authority of dnsblockd on evo-x2: the block page answers HTTPS with certificates minted from it                                                    |
| `host-key.sha256`  | nowhere                                                          | The fingerprint of the television's SSH host key; the script proves it before it sends anything                                                                   |
| `apply.sh`         | nowhere (it becomes `bin/television-apply`)                      | Puts the three above on the television, starts the hook the way the boot does and reads every fact back, among them whether the hook ran since the kernel of the set started; `--check` compares only |

`pkgs/television.nix` renders them: the hook and the script take the television's address from
`platforms/common/dns-local.nix` (`hostRecords.television`) and the two addresses of evo-x2 and dnsblockd from the
defaults of `networking.local` (`platforms/nixos/system/local-network.nix`).

## Run it

```bash
nix run .#television             # put the files there, start the hook through run-parts, compare
nix run .#television -- --check  # compare only
```

Both exit non-zero on any `DIFF` line. The script proves the television's host key first, so a device that takes
the television's address cannot be handed the key. The line `ran this boot` is the proof of the boot: the hook
writes the age of the kernel into `/tmp` of the set when it runs, `/tmp` is empty at every boot, and the script
reads that file back. `television-hook.service` on evo-x2 runs the same comparison every ten minutes
([docs/services/lg-tv.md](../../docs/services/lg-tv.md), "Kept true from evo-x2").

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

## Undo

Nothing of this lives on a partition of its own. On the television:

```sh
rm /var/lib/webosbrew/init.d/50-systemnix          # the next boot runs without the hook
rm -r /var/lib/webosbrew/systemnix                 # the certificate
iptables -F SYSTEMNIX_OUT; iptables -F SYSTEMNIX_IN  # right now: DNS and the telnet shell are open again
```

The root access itself comes from the Homebrew Channel; its own application removes it. Runbook:
[docs/services/lg-tv.md](../../docs/services/lg-tv.md).
