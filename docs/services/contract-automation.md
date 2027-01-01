# contract-automation (the intercompany contract calculator and document renderer)

**In tree since 2027-01-01, not deployed at authoring: live on evo-x2 from the first deploy that carries it.** The service form of german-business-contract-automation (GBCA, `github:LarsArtmann/german-business-contract-automation`): the calculator, validator and document renderer for intercompany contracts — loan netting, ownership percentages, capital changes — over a YAML contract structure. It computes and renders; it keeps nothing.

## How it works

| What                          | What it is                                                                                                                                                                                                                                                                                                                                    |
| ----------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `contract-automation.service` | `business-contract-automation serve --config <rendered>` on `127.0.0.1:8133` as far as the LAN is concerned: the binary itself listens on **every** interface (`Addr: ":" + port`, `internal/server/server.go:132` at the locked revision; the config key `server.host` is read by no code). `Type=exec`: active only once `/health` answered |
| The loopback rule             | One firewall line (`lib/default.nix` `loopbackOnlyTcpPort`, the FIRST rule of `nixos-fw`, v4 and v6): `--dport 8133 ! -i lo -j REJECT`. It guards the wire alone — a process of this host reaches the port on any of its addresses, over loopback. The binary must keep its egress: it fetches the ECB's rates                                |
| User, state                   | `DynamicUser`, no `StateDirectory`, no secret, no backup: `serve` makes no file (the writes are the CLI's render path). What it computes leaves as the answer                                                                                                                                                                                 |
| Where it runs                 | The flake input's root (`WorkingDirectory` = the input's store path): it serves `./web/static` relative to it and reads `docs/openapi.yaml` there                                                                                                                                                                                             |
| PDF                           | typst, on the unit's `path` (`systemd.services.<unit>.path`): the server finds it on the PATH (`typst/compiler.go:118`). Without it the unit starts healthy and every PDF is a 503 — see Traps                                                                                                                                                |
| Memory                        | `MemoryMax=1G`; the probe (a validation, a calculation, a PDF) ran under 1G; the VM test reads `MemoryCurrent` after the same three                                                                                                                                                                                                           |
| `contracts.<domain>`          | The vHost, `vHost.layer = "protected"`: forward-auth outside the LAN, the LAN trusted (a Layer 2 door: the app has no sign-in of its own). Its probe path is `/health`. A local DNS name (`platforms/common/dns-local.nix`) and a PapDashboard tile                                                                                           |
| The rate limit                | The server's own: 60 requests a minute, burst 10, the loopback trusted as a proxy. The functional check runs every five minutes                                                                                                                                                                                                               |

**One outbound dependency, lazy.** A calculation that names a currency other than EUR makes the server fetch the ECB's daily rates (`internal/infrastructure/ecb/`). `/health` checks the client's wiring and touches no network. This is why the unit has no address filter: `IPAddressDeny=any` would cut the ECB off with everything else.

**Its sample input is not ours.** `GET /api/template` prints upstream's sample contract, which carries real names. Nothing of it is copied into this tree: the functional check sends the neutral input beside the module (`contract-automation-probe.yaml`: two placeholder companies, EUR only, one loan each way).

## The exchange rates, measured (2027-01-01)

With the binary in a unit shaped like the module's, two loans changed to USD:

| Case                               | First calculation | Next           | The answer                                                                                             |
| ---------------------------------- | ----------------- | -------------- | ------------------------------------------------------------------------------------------------------ |
| The ECB reachable                  | 0.33 s, 200       | 1.3 ms, 200    | `has_fx_rates: true`, `exchangeRates: {USD: 0.9447…}` (the ECB's rate of the day)                      |
| The ECB unreachable (a dead proxy) | **6.0 s**, 200    | **6.0 s**, 200 | `has_fx_rates: true`, `exchangeRates: {USD: 0.92}` — the hardcoded fallback (`ecb/service.go:182-185`) |

So an unreachable ECB costs every non-EUR calculation six seconds (three retries two seconds apart) and **the answer does not say so**: the container turns the library's `AllowFallback` on (`internal/application/container.go:374`; the library itself defaults it off "for accuracy"), the answer keeps `has_fx_rates: true`, and the rendered document names the ECB as its source. An upstream defect, queued in `docs/todo/upstream.md`; nothing in this tree can see it from the outside.

## Ops

```bash
# the unit: active (running) only once /health answered
systemctl status contract-automation.service
journalctl -u contract-automation.service -n 50
# what the listener is (every interface; the firewall is what keeps the LAN off it)
ss -Hltn 'sport = :8133'
# the first rule of the chain, v4 and v6 (the listing opens with the chain's
# declaration, -N; the rule is its first -A line)
iptables -S nixos-fw | grep -- '^-A ' | head -n 1
ip6tables -S nixos-fw | grep -- '^-A ' | head -n 1
# the two checks, as gatus sends them
curl -fsS http://127.0.0.1:8133/health
# the page, inside the LAN
#   https://contracts.<domain>
```

## Traps

- **`Path` is no key of `[Service]`.** The first version of the module wrote `serviceConfig.Path = [ pkgs.typst ]`; systemd logged `Unknown key 'Path' in section [Service], ignoring` (visible only in the VM test's guest journal) and the unit started healthy without typst — every PDF would have been a 503. The pure test of the time read that same key and passed (a render check proving a shape, never an effect). The tool belongs on `systemd.services.<unit>.path`, which NixOS renders into the unit's environment; pinned by an assertion, the corrected check and a negative leg (2027-01-01).
- **A firewall rule cannot keep this host's own processes off a port.** A request to the machine's own LAN address travels over loopback, so `! -i lo` lets it through; the rule guards the wire alone (read in the VM guest). The kernel address filter is the mechanism that also covers the host itself — and it would cut the ECB off.
- **`iptables -S <chain>` opens with the chain's declaration** (`-N nixos-fw`); the rules are its `-A` lines, printed in iptables' own dialect (the negated interface before the port: `! -i lo -p tcp -m tcp --dport 8133 -j REJECT`), not in the order the command gave them. A reading of `head -n 1` finds the declaration, never a rule.
- **The VM test's shell runs with `errexit` and `pipefail`:** `curl …; test $? -eq 7` ends at the failing curl (switch `set +e` for that read), and `curl … | grep -q` fails the writer with SIGPIPE when the body is more than grep reads before it exits. Bodies are read whole and matched in Python there.
- **The test driver type-checks its script:** `wait_for_open_port` takes an `int` (a string literal of digits is refused), and an int interpolated into a Nix `''` string needs `toString` (2027-01-01, two failed driver builds).
