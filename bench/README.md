# CPU benchmark suite and its recorded runs

`bench-run`, the toolchain it measures with, the script that compares two runs, and every run
recorded so far. This is the versioned copy. The machines' runs are pulled from them into
`/mnt/pool/archive/cpu-benchmarks/` on the pool first (raw, unedited, the same files), and this
directory holds the final copy (owner's answer to the 2026-12-11 question where the results
belong). The bootable stick that should carry the same tools is
LarsArtmann/SystemNix#152.

## Layout

| Path                             | What                                                                                                                                                                                                               |
| -------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `bench-run`                      | the runner: a warm-up, one process per test, an environment snapshot, a manifest and a summary. `./bench-run --list` prints every test with its category (40 on 2026-12-14)                                        |
| `bench-watchdog.sh`              | the watchdog of a run on a board with little memory: started beside the runner as its own unit, outside the run's cgroup. Every two seconds it reads `MemAvailable` and `SwapFree`; when both are low for three readings in a row it kills the run's whole cgroup and says so. It forks nothing and needs no ssh (the VM check `checks.x86_64-linux.bench-watchdog`, 18 checks) |
| `toolchain/`                     | the pinned toolchain, a flake of its own with its own lock. Nothing in the tree imports it, on purpose: the tools stay on the nixpkgs revision the recorded runs were measured with                                |
| `compare-installer-vs-nixos.sh`  | prints the comparison tables of a run's README: `compare-installer-vs-nixos.sh <first run directory> <second run directory>`, for any two runs of the same layout (the 7-Zip rows come out as one combined column) |
| `redact-run.sh`                  | takes what identifies one physical machine out of a run directory before it is committed here: `redact-run.sh <run directory>`. A second pass changes nothing; a directory on the pool is refused                  |
| `results/<machine>/<timestamp>/` | one recorded run, complete                                                                                                                                                                                         |

## What is in a run directory

| File            | What                                                                                                                  |
| --------------- | --------------------------------------------------------------------------------------------------------------------- |
| `README.md`     | what was run, on which system, what the rows mean, and (for the second run) the comparison with the first             |
| `manifest.tsv`  | test, category, start time, duration, exit code, output file, in execution order                                      |
| `summary.txt`   | the manifest plus the headline numbers grepped from the raw output                                                    |
| `raw/`          | verbatim tool output, plus the yaml or json a tool can emit                                                           |
| `environment/`  | lscpu, cpuinfo, dmidecode, lshw, lsblk, sensors, cpufreq, tool paths and versions, the store closure, input checksums |
| `freq-temp.log` | every 2 s: average MHz, hottest sensor, power supply state                                                            |
| `skipped.txt`   | tests that were selected but not run, with the reason                                                                 |
| `launcher/`     | the script that started the run and the output and exit files of its systemd unit                                     |
| `bench-run`     | the exact runner that produced the run                                                                                |
| `SHA256SUMS`    | hashes of the run's files                                                                                             |

A recorded run is evidence, and nothing under `results/` is edited for content, format or
lint: each run is what was pulled from the machine, and `cd <run> && sha256sum -c SHA256SUMS`
proves every file the run wrote (92 and 91 files on 2026-12-14). One difference to the pool archive
is deliberate, because this repository is public: what identifies one physical machine reads
`<redacted>` here. That is the serial numbers, the system UUID, asset tags and the OEM's strings of
`environment/dmidecode.txt`, the `SERIAL` column of `environment/lsblk.txt`, the `serial` and `uuid`
values of `environment/lshw.json` that are not MAC addresses, the `Serial` line of
`environment/cpuinfo.txt` (the one place a board without a DMI table names itself, as the Pi does),
and a disk serial a README quotes. `redact-run.sh` makes that difference and refreshes the lines of
`SHA256SUMS` it touches; three files of the laptop's first run, four of its second, and three of
each rpi3-dns run differ from the archive, and the archive holds the originals. The check
`checks.x86_64-linux.bench-redact` proves what the script takes out, what it leaves, and that it
writes nothing when a taken-out value sits in a file it does not know.

## Recorded runs

Dell Latitude E5450 (2015), Intel Core i5-5300U (2 cores, 4 threads), 8 GiB RAM, Samsung SSD
850 EVO 500 GB. It is called `finn-2019-laptop` after its name in the other archives on the
pool; as a NixOS host it is `broadwell` (`docs/services/broadwell.md`).

| Run                                                                                           | System                                                                                                                                                                                   | Manifest rows |
| --------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------- |
| [`20261211T194554Z-installer`](results/finn-2019-laptop/20261211T194554Z-installer/README.md) | the NixOS 24.11 installer, run from RAM, the disk still holding Windows                                                                                                                  | 41            |
| [`20261212T025221Z-nixos`](results/finn-2019-laptop/20261212T025221Z-nixos/README.md)         | the installed NixOS 27.05, kernel 6.18.67, about fifty minutes after its first boot                                                                                                      | 40            |
| [`20261218T195029Z-systemnix`](results/finn-2019-laptop/20261218T195029Z-systemnix/README.md) | the system deployed from this repository (generation 9: the desktop with its btop window, the Forgejo runner, the NetBird client), kernel 6.18.68, twelve minutes after a reboot into it | 40            |

Both ran with the same tool closure and the same input bytes, on mains. What the second
README's comparison says: CPU, memory, crypto and compression agree within 5.2% except
`sysbench threads` (21.8% fewer events); the UnixBench composite score is 20.8% (1 copy) and
27.1% (4 copies) lower, in its File Copy, Pipe Throughput and System Call Overhead tests; the
three fio reads are 1.9 to 3.6 times faster. The first run has one row with a non-zero exit
(`geekbench`, 127, explained there); the second has none.

The third run (2026-12-18) is the answer to "what does the deployed configuration cost":
against the second, every CPU, memory and crypto row is 0.3% to 5.9% lower, compression is 1%
to 8% slower, the UnixBench score 1.5% (1 copy) and 2.6% (4 copies) lower, the sequential disk
read 40% faster. All three runs carry no row with a non-zero exit. The cause of the lower rows
is not established: the kernel and nixpkgs are a week apart, and this state runs a desktop with
a btop updating twice a second, a runner and the NetBird client; its README says how to tell
the two apart. One defect of that state fell into the run: the NetBird daemon was restarted
once by the laptop's watch, which was broken in that generation (explained there).

**Comparing machines.** The suite has measured one machine, in three states. No second machine
has a run, so no number says how this laptop compares with any other computer: evo-x2 is never
measured (below), and no other machine has been spared for the forty minutes and the identical
tool closure. Every comparison in this directory is between states of one machine.

## Build the toolchain

```bash
nix build ./bench/toolchain --no-link --print-out-paths          # bench-tools
nix build ./bench/toolchain#bench-tools-unixbench --no-link --print-out-paths
nix build ./bench/toolchain#bench-tools-geekbench --no-link --print-out-paths
nix build ./bench/toolchain#packages.aarch64-linux.default --no-link --print-out-paths          # for an arm64 board
nix build ./bench/toolchain#packages.aarch64-linux.bench-tools-unixbench --no-link --print-out-paths
```

`flake.lock` is the pin: nixpkgs f13cc2263db2091fb4650f8029eb334455cbde33
(27.05.20261206.f13cc22). Built from this directory on 2026-12-14, the default output is
`/nix/store/1s55957nmayg26m6gx929qi323w9lm13-bench-tools` and the UnixBench extra is
`/nix/store/ywpfb83nqc7g4pr6wkvjlsl8z5y4245l-bench-tools-unixbench`: the two store paths both
recorded runs name in `environment/toolchain.txt`. The maintained runner ran five tiny tests
from this directory with that toolchain on the same day (exit 0, nothing skipped). `nix flake
update` moves the pin and starts a new suite version: it is a decision, never a side effect,
and runs from two versions are not comparable.

The three commands are also the flake's proof, and it needs one: Nix hands `outputs` a `self`
beside its inputs, so the function takes `{ nixpkgs, ... }`. From 2026-12-15 to 2026-12-18 it
took `{ nixpkgs }` (a dead-code fix that dropped the unused argument) and nothing could
evaluate the flake: `nix build` reports that as `does not provide attribute
'packages.x86_64-linux.default'`, and only
`nix eval --impure --expr '(builtins.getFlake (toString ./bench/toolchain)).packages.x86_64-linux.default'`
names the cause (`function 'outputs' called with unexpected argument 'self'`). Built again on
2026-12-18 with the three commands above: the same two store paths, so the same closure the
recorded runs name (the Geekbench extra is
`/nix/store/h5b3dvz1zy52p4yg2nmf4xld5b9xpq1f-bench-tools-geekbench`).

The aarch64 build of the same pin was made on evo-x2 on 2026-12-19 with the last two commands
above (4 min 43 s: four derivations of its own built there, 25 paths fetched, every tool from the
cache): the default output is `/nix/store/49zb40r72p21f5pkv9qhyc7b36472lw1-bench-tools` and the
UnixBench extra is `/nix/store/w39v2iby1aq6kwmvk3v39j0jq5fglswq-bench-tools-unixbench`. The two
rpi3-dns runs name them in `environment/toolchain.txt`. The two closures together are 791 MiB in
163 paths.

## Run a machine

1. Get the identical tool closure onto the target, so the results stay comparable:
   `nix copy --to ssh://root@<address> $(nix build ./bench/toolchain --no-link --print-out-paths)`.
   If `nix copy` cannot start the remote store, use the export form:
   `nix-store --export $(nix-store -qR <path>) | ssh root@<address> 'PATH=/run/current-system/sw/bin:$PATH nix-store --import'`.
2. On the target, as root:
   `PATH=/nix/store/<hash>-bench-tools/bin:$PATH BENCH_NO_NIX=1 ./bench-run -o /root/<machine>-<timestamp> -d /dev/<disk>`
3. Categories are `cpu memory crypto compress mixed disk long`. Without a test list every test
   runs except the opt-in ones: `long` (UnixBench, an hour and more on a slow machine, needs
   `bench-tools-unixbench` on PATH), `geekbench` (unfree, and every run is uploaded to the
   public Geekbench Browser), and `disk`, which needs `-d`. A tool missing from PATH is
   recorded in `skipped.txt`, not as a manifest row. So is `7zip-max` when the machine has less
   memory free than its all-thread benchmark holds: the runner reads what is free when the test
   is due and asks for 228 MiB per thread, two threads at least. The figure is 7-Zip's own (26.06
   prints 437 MB at one thread, 444 at two, 889 at four, 1779 at eight); the peak resident set
   measured beside it is 419, 456, 895 and 1754 MiB (2026-12-20).
4. Pull the run directory to the pool archive under
   `/mnt/pool/archive/cpu-benchmarks/<machine>/`, add `SHA256SUMS`, `launcher/` and `README.md`,
   run `bench/redact-run.sh` on a copy of it outside this tree, and move that copy here under
   `results/<machine>/` only then: the auto-committer commits what it finds in the tree within
   minutes (the raw copies of the first two runs were committed that way on 2026-12-14, before the
   redaction existed). Check the sums. The archive stays as it was recorded.

With nix and internet on the target, `./bench-run` alone also works: it wraps itself in
`nix shell`. The tools then follow the target's nixpkgs, the closure differs from the recorded
runs, and `environment/toolchain.txt` shows that.

The core closure is 452 MB and the UnixBench extra 487 MB. On a live system they land in the
RAM-backed store, so stop the desktop first (`systemctl isolate multi-user.target`) when the
machine has little RAM.

## Compare runs only when

- `environment/toolchain-pin.txt` names the same nixpkgs revision,
- `manifest.tsv` lists the same tests,
- the machine ran on mains (last column of `freq-temp.log`),
- durations are read as whole seconds: 0 means under one second.

## Do not

- **Do not measure on evo-x2.** It is a shared agent host (load average 60 to 150 on 32 cores on
  2026-12-11). A run there is a correctness check only (`-t 1`, `BENCH_INPUT_MIB=2`,
  `BENCH_7ZIP_ITER=1`), never a number.
- **Do not give the suite a board that cannot hold `7zip-max`, trusting a limit on its unit to
  keep the test to itself.** rpi3-dns (885 MiB, 250 MiB free beside its services) ran every
  category on 2026-12-19 with `MemoryMax=600M` on its unit. 7-Zip shrank its dictionaries to
  455 MB for the four-thread form, so the test stayed under that limit, and at the 16 MB
  dictionary the board ran out anyway (23:16): its journal is silent until 01:20:28, its
  keepalived entered FAULT, and the Gatus check `RPi3 DNS Failover Node` failed three times in a
  row by 23:21:54. The one-hour timeout of the test reached it at 01:20:27, after 7581 s. The
  runner skips the test on such a board now (above); the 39 other tests of that run left the node
  answering.
- **Do not edit a runner while a run is executing it.** Bash reads scripts incrementally; the
  2026-12-11 smoke run ended in `cho: command not found` and no summary after an edit.

## The maintained runner against the recorded ones

`bench-run` here is the maintained copy. On 2026-12-14 it is the copy inside the second
recorded run plus two lint fixes (a shellcheck note for the command templates, and `N=$(nproc)`
declared before it is exported): every test registration is identical. It has no `.sh` suffix,
so BuildFlow's shfmt and shellcheck steps do not see it: run `shellcheck bench/bench-run` and
`bench-run --list` after an edit. The copies inside the runs are the ones that produced them
and never change.
