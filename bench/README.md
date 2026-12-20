# CPU benchmark suite and its recorded runs

`bench-run`, the toolchain it measures with, the script that compares two runs, and every run
recorded so far. This is the versioned copy. The machines' runs are pulled from them into
`/mnt/pool/archive/cpu-benchmarks/` on the pool first (raw, unedited, the same files), and this
directory holds the final copy (owner's answer to the 2026-12-11 question where the results
belong). The bootable stick that should carry the same tools is
LarsArtmann/SystemNix#152.

## Layout

| Path                             | What                                                                                                                                                                                                                                                                                                                                                                            |
| -------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `bench-run`                      | the runner: a warm-up, one process per test, an environment snapshot, a manifest and a summary. `./bench-run --list` prints every test with its category (40 on 2026-12-14)                                                                                                                                                                                                     |
| `bench-watchdog.sh`              | the watchdog of a run on a board with little memory: started beside the runner as its own unit, outside the run's cgroup. Every two seconds it reads `MemAvailable` and `SwapFree`; when both are low for three readings in a row it kills the run's whole cgroup and says so. It forks nothing and needs no ssh (the VM check `checks.x86_64-linux.bench-watchdog`, 18 checks) |
| `toolchain/`                     | the pinned toolchain, a flake of its own with its own lock. Nothing in the tree imports it, on purpose: the tools stay on the nixpkgs revision the recorded runs were measured with                                                                                                                                                                                             |
| `compare-installer-vs-nixos.sh`  | prints the comparison tables of a run's README: `compare-installer-vs-nixos.sh <first run directory> <second run directory>`, for any two runs of the same layout (the 7-Zip rows come out as one combined column)                                                                                                                                                              |
| `redact-run.sh`                  | takes what identifies one physical machine out of a run directory before it is committed here: `redact-run.sh <run directory>`. A second pass changes nothing; a directory on the pool is refused                                                                                                                                                                               |
| `results/<machine>/<timestamp>/` | one recorded run, complete                                                                                                                                                                                                                                                                                                                                                      |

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

Raspberry Pi 3 Model B Rev 1.2 (2016), Broadcom BCM2837 (4 cores of Cortex-A53 at 1.2 GHz, `arm64`),
1 GB of RAM, an SDHC card of 29.7 GiB. It is the fleet's `rpi3-dns`, the BACKUP node of the LAN's DNS
pair (`docs/services/rpi3-dns.md`), and it keeps serving while a run goes on: nothing is stopped for a
run, so its rows are this board beside its services, with 230 MiB free.

| Run                                                                                   | System                                                                                                                                         | Manifest rows |
| ------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------- | ------------- |
| [`20261219T220016Z-systemnix`](results/rpi3-dns/20261219T220016Z-systemnix/README.md) | the system deployed from this repository (the generation of 2026-12-09), kernel 6.18.65; a deploy of another session switched it in the middle | 40            |
| [`20261220T142708Z-systemnix`](results/rpi3-dns/20261220T142708Z-systemnix/README.md) | the system deployed from this repository (the generation of 2026-12-16), kernel 6.18.65, the same boot of the board                            | 40            |

The first run is the record of an incident: its nineteenth test, `7zip-1`, took 437 MB on a board
with 250 MiB free, its twentieth filled zram, and the board answered nothing for two hours and four
minutes; the 17 rows measured before that stand, and its README says which. The second run is the
first clean run of the board (58 min 36 s, no row with a non-zero exit, its DNS answering from the
first row to the last): 7-Zip at one dictionary of 4 MiB, `stressapptest` on 192 MB, the run in a
unit capped at 330M beside the watchdog. Both carry the aarch64 build of the pin and the same input
bytes as the laptop's runs. What the second README says against the laptop's third run: one core of
the Pi does a third of the laptop's `sysbench cpu` events and its four cores 42%; nbench's integer
index is 9.5 times lower and its floating-point index 15 times; one thread streams memory 7.7 times
slower; `xz -9` takes 8.1 times longer on incompressible bytes; UnixBench's index is 6.4 (1 copy)
and 5.3 (4 copies) times lower; the card reads 23.1 MB/s where the SSD reads 549.5 MB/s. The Pi's
two runs agree within 2.8% on their single-thread CPU rows and are 8.8% to 14.4% apart on three
all-thread rows.

**Comparing machines.** The suite has measured two machines: the laptop in three states and the Pi
in two. A comparison of the two reads a row only where the row means the same on both. The pin and
the input bytes are the same everywhere; four things are not. (1) The stress-ng rows with `all`,
`fft` and `matrixprod` are not CPU speed across architectures: a long double is software on arm64
(the run's README says so). (2) A 7-Zip `Tot` line is compared only between runs that measured the
same dictionaries: by default 7-Zip measures rows 22 to 25 on an 8 GB laptop as on a 1 GB Pi (437 MB
at one thread, 889 at four), and the Pi's second run measured row 22 alone (`BENCH_7ZIP_DICT=22`);
a row against the same row compares, and that run's README has row 22 against the laptop's. (3)
`stressapptest` copies half of `MemTotal` by the runner's rule, 3909 MB on the laptop and 192 MB on
the Pi, and its rate follows the size. (4) UnixBench's file tests and the fio rows read an SSD there
and an SD card here. Every other row of a Pi README is a comparison of two machines, and each Pi
README also says how far apart the Pi's own two runs are. evo-x2 is never measured (below).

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
   `nix copy --to ssh-ng://root@<address> $(nix build ./bench/toolchain --no-link --print-out-paths)`
   (the `ssh-ng://` store; the `ssh://` one sends `--serve` to a nix 2.35.6 daemon, which answers
   `unrecognised flag '--serve'`). If `nix copy` cannot start the remote store, use the export form:
   `nix-store --export $(nix-store -qR <path>) | ssh root@<address> 'PATH=/run/current-system/sw/bin:$PATH nix-store --import'`.
   Then hold the closure on the target, or its next garbage collection deletes it:
   `nix-store --add-root /root/bench-tools -r <path>` for each of the two paths (on the Pi its
   `nix-gc.timer` removed the toolchain at 06:02 on 2026-12-20, hours after the first run had ended).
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
runs, and `environment/toolchain.txt` shows that. Never on a board with little memory: there every
call carries `BENCH_NO_NIX=1` (below).

The core closure is 452 MB and the UnixBench extra 487 MB. On a live system they land in the
RAM-backed store, so stop the desktop first (`systemctl isolate multi-user.target`) when the
machine has little RAM.

**A board with little memory** (1 GB, or under 300 MiB free beside its services). rpi3-dns paid for
these rules with two outages in one night, each of about two hours, in which the LAN's backup DNS
node answered nothing.

- **Every call of the runner carries `BENCH_NO_NIX=1`**, `--help` and `--list` included. Without it
  the runner wraps itself in `nix shell --impure nixpkgs#sysbench`, and nix evaluating nixpkgs on
  such a board takes all of its memory: on the Pi, at 03:46:55 on 2026-12-20, the journal went
  silent at 03:50:38 and the kernel's OOM killer ended it at 06:02:23 (`nix`, 314 MB resident).
  `--help` and `--list` no longer wrap; nothing named `nix` runs on such a board outside a unit with
  `MemoryMax`, the receiving end of the copy included.
- **The run is a unit with a net no test reaches**, and one test that dies at the net is a row with
  its exit code, not the end of the run:
  `systemd-run --unit=bench-run -p MemoryMax=330M -p MemorySwapMax=64M -p OOMPolicy=continue -p OOMScoreAdjust=1000 /run/current-system/sw/bin/bash <launcher>`
  (the launcher puts the two tool paths on PATH and exports `BENCH_NO_NIX=1`).
- **The watchdog starts first, as its own unit**:
  `systemd-run --unit=bench-watchdog /run/current-system/sw/bin/bash /root/bench-watchdog.sh`.
  A unit's limit alone does not keep the board answering: in the first incident the test stayed
  under `MemoryMax=600M` and the board thrashed for two hours all the same, because the limit counts
  the unit's own resident memory while the kernel feeds it from the page cache of everything else.
  The watchdog reads what the whole board has left, every two seconds, and kills the run's cgroup
  when `MemAvailable` is under 70 MiB and `SwapFree` under 60 MiB for three readings. A guard on
  another machine cannot do that: ssh does not get into a board in that state.
- **The two tests that size themselves are sized to what is free**: `BENCH_7ZIP_DICT=22` (7-Zip
  sizes its benchmark by the machine's TOTAL RAM, not by what is free, and takes 437 MB at one
  thread and 889 at four for its rows of up to 32 MiB; at dictionary 22 it holds 57 MB and 130 MB)
  and `BENCH_SATM_MB` (the runner's rule is half of `MemTotal`, 442 MB on the Pi; 192 there).

What the tests hold, measured beside them on 2026-12-20 (x86_64, the same tool versions, resident
set at its largest):

| Test                                  | Holds                                        |
| ------------------------------------- | -------------------------------------------- |
| `xz -9 -T1` on the 16 MiB inputs      | 208 MB, the largest of the suite             |
| `zstd -19 -T1`                        | 114 MB                                       |
| `zstd -b1 -b3 -b9 -b19`               | 121 MB                                       |
| `stress-ng --stream` (1 or 4 workers) | about 110 MB                                 |
| `7zz b` at its own choice             | 437 MB (1 thread), 889 to 895 MB (4 threads) |
| `7zz b -md=22`                        | 57 MB (1 thread), 117 to 130 MB (4)          |
| `stressapptest -M 192` on the Pi      | 201 MiB resident, 24 MB in swap              |
| `xz -1 -T1`, `zstd -1 -T1`            | 9 MB, 15 MB                                  |
| `gzip -6`, `bzip2 -9`, `nbench`       | 2 MB, 7 MB, 3 MB                             |
| `stress-ng --memcpy`                  | 19 MB                                        |

A net is sized to what the board has free and what its largest test holds: 330M on the Pi, whose
largest test peaked at 239 MiB. One such net shapes what it holds back: UnixBench's four-copy file
copy waited for the card through the page cache of a 330M unit and read half of what it read in a
600M one (the second run's README says it).

## Compare runs only when

- `environment/toolchain-pin.txt` names the same nixpkgs revision,
- `manifest.tsv` lists the same tests,
- the machine ran on mains (last column of `freq-temp.log`),
- durations are read as whole seconds: 0 means under one second,
- a row that another run's row is held against comes from where both boards had their memory: the
  run's README says which rows stand and which were measured in or after a storm,
- across two machines or two settings, only rows that mean the same on both (the stress-ng rows with
  `all`, `fft` and `matrixprod` across architectures, a 7-Zip `Tot` over different sets of
  dictionaries, and `stressapptest` at two region sizes do not).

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
- **Do not call the runner on a board with little memory without `BENCH_NO_NIX=1`, not even for
  `--help`.** On 2026-12-20 at 03:46:55 `/root/bench-run --help` on the Pi wrapped itself in
  `nix shell --impure nixpkgs#sysbench`: nix evaluated nixpkgs on the board, its keepalived went
  FAULT at 03:49:36, its journal is silent from 03:50:38 to 06:02:19, and only the kernel's OOM
  killer ended it, at 06:02:23. Two hours and twelve minutes, for a usage text. The runner answers
  `--help` and `--list` without nix since.
- **Do not trust a unit's `MemoryMax` to keep a board answering, and do not put the run's guard on
  another machine.** The first incident stayed under its limit and thrashed anyway; every guard that
  reached the board through ssh ended at its first ssh failure. `bench-watchdog.sh` runs on the
  board, forks nothing, and needs no connection. And the one-thread test before the first storm,
  `7zip-1`, had already taken the board to 55 MiB available and 8 MiB of swap free at 23:13:40,
  three minutes before its journal went silent: it keeps no memory floor in the runner, and on a
  board this size it needs `BENCH_7ZIP_DICT`.
- **Do not edit a runner while a run is executing it.** Bash reads scripts incrementally; the
  2026-12-11 smoke run ended in `cho: command not found` and no summary after an edit.

## The maintained runner against the recorded ones

`bench-run` here is the maintained copy. On 2026-12-14 it is the copy inside the second
recorded run plus two lint fixes (a shellcheck note for the command templates, and `N=$(nproc)`
declared before it is exported): every test registration is identical. It has no `.sh` suffix,
so BuildFlow's shfmt and shellcheck steps do not see it: run `shellcheck bench/bench-run` and
`bench-run --list` after an edit. The copies inside the runs are the ones that produced them
and never change.

What the maintained runner has beyond the copy inside the Pi's first run (2026-12-20): a memory
floor for `7zip-max` (the test is skipped on a board that cannot hold it), `BENCH_7ZIP_DICT`, and
`--help` and `--list` that no longer start `nix shell`. Beyond the copy inside its second run:
nothing; that run's copy is the maintained one. `bench-watchdog.sh` is new beside it, and
`compare-installer-vs-nixos.sh` names each run's disk from its own fio file since 2026-12-20
(`/dev/sda` in the laptop's runs, `/dev/mmcblk0` in the Pi's).
