# llama-chat — InboxClean's chat agent brain

Socket-activated llama.cpp in **router mode** (since 2026-12-06), serving
Qwen4-35B-A3B-Uncensored (Atomic Dynamic Q5_K_M) with native tool calls,
OpenAI-compatible at `127.0.0.1:8850/v1` — the brain since 2026-12-11, when
it replaced Lars's abliterated Qwen3.6 35B-A3B MoE; on the iGPU (HIP build,
all layers in GTT) since
2026-11-28, CPU before that. On-demand since 2026-11-18 (freeze-41 report item 30,
the module's sanctioned return path after the Nov 2-3 freeze chain retired
the always-on posture): a public systemd socket (`llama-chat.socket`,
Accept=true) owns :8850, each client connection spawns a per-connection
socat bridge (`llama-chat@<conn>.service`) that dials the private backend
(`llama-chat.service`, :8851). An idle TTL (60 min without bridge traffic)
stops the backend; the next connection restarts it.

**The backend is the router, and the router holds no weights.** It parses an
INI preset (`/nix/store/…-llama-chat-models.ini`, generated from
`services.llama-chat.{modelPath,alias,ctxSize,thinkingDefault}` plus
`router.models`) and spawns one child `llama-server` per model that a request
NAMES, so `/v1/models`, `/health`, `/props`, `/metrics` and the web UI answer
in milliseconds whether or not anything is loaded. Measured on this box
(llama.cpp 1.1.0 b1b770d, scratch unit, 2026-12-06): router start 1.5 s,
RSS 211-220 MB, catalogue listed with every model `unloaded`; the first
completion naming a model pays the cold load and then answers (0.5B GPU
model: 37 s end-to-end including generation); `--sleep-idle-seconds`
unloads a model after the idle window while four listing probes across 32 s
left it asleep; reload from sleep 5.9 s. The psi-wait-gate moved out of the
backend's `ExecStartPre` into the bridge, because the router is not what maps
the weights — the child is, and only a request can spawn one: a bridge whose
PRIMARY model is cold waits up to 180 s for io-PSI calm and then PROCEEDS
(`--on-exhausted proceed`, the waiting gate's own "never refuse" contract; the
bridge's own 1800 s deadline still bounds the whole connection); a bridge whose
primary model is already loaded dials straight through. The cold test is keyed
on the primary model id, not "is ANY preset unloaded": with the `bonsai`
catalogue entry permanently unloaded, the old whole-catalogue test made EVERY
connection pay the gate (2026-12-07).

## Why this shape

- **Interactive agent turns** (InboxClean `/chat` dashboard, one turn bounded
  at 3 min) need first-token latency in milliseconds. FastFlowLM (:52625)
  cold-loads its NPU model for 2-5 min, idle-unloads hourly, and is the
  memory-emergency-guard's designated sacrifice — it serves the ASYNC
  consumers (paperless-gpt tagging, commit-message generation) and stays
  theirs. Ollama is owner-REJECTED as an AI-stack foundation (standing
  directive 2026-10-12: "bad abstraction on top of llama.cpp — I do not want
  ollama"). Never wire a SystemNix service to it. The evo-x2 instance was
  REMOVED the same day (service, gatus check, dashboard tile, SigNoz rule,
  DMS widget, port 11434, ai-models paths); `/data/ai/models/ollama` (~15 G)
  is owner-reclaim residue.
- **iGPU, with CPU as the escape hatch** (`services.llama-chat.accelerator`,
  owner directive 2026-11-27: "ALL AI models should be ran on iGPU or NPU and
  NEVER on the CPU"): the HIP/ROCm build from the root nixpkgs
  (`lib/rocm.nix` `llamaCppHip`, the derivation behind ai-stack's
  `llama-server-rocm`), `--gpu-layers all --load-mode <loadMode> --parallel <slots>
  --no-kv-unified` (slots: see "Slots" below).
  **Load mode** (`services.llama-chat.loadMode`, iGPU only): `mmap` (default
  since 2026-12-11) keeps the file memory-mapped and adds `--lazy-mode on`, so
  tensors llama.cpp marks lazy are read from disk on demand; `none` (the pin
  2026-11-28..2026-12-11) makes every tensor resident. The Qwen4 brain's
  second shard is one lazy tensor, 15.36 GB of the 43.65 GB file, so `mmap` is
  what makes it fit the box: 28.28 GB in GTT. The cpu posture passes no flag.
  It was CPU from 2026-10-05 because the llama.cpp/ROCm path wedged under
  systemd units on gfx1150 (freeze #5, 2026-09-18 — even the rev-pinned
  0.3.0 build; see llama-rag.nix). That wedge was attributed upstream to the
  MMAP load path (llama.cpp #19482, ROCr userptr registration;
  docs/status/2026-11-14_07-59_llama-cpp-spin-upstream-attribution.md) and
  llama.cpp ≥0.9 leaves that path on iGPUs (`--load-mode auto` → none). A
  2026-12-05 re-read found the wedge builds already resolving `auto` to
  `none`, so no wedged load was an mmap upload; the first forced `--load-mode
  mmap` soak on this iGPU (2026-12-11, Qwen4) PASSED. The
  flip was verified under the unit-shaped sandbox BEFORE the config changed —
  numbers, method and the open risks:
  docs/status/2026-11-28_03-20_llama-chat-igpu-flip-hip-build-verified.md.
  Rollback = `accelerator = "cpu"` in configuration.nix + deploy. The module
  header carries the guardrails (start contract, one slot, device cgroup,
  re-soak-before-deploy).
- **Native tool calls**: `--jinja` applies the GGUF's chat template (Qwen4's
  since 2026-12-11, the Qwen3.6 tune before),
  so OpenAI-format `tools` produce real `tool_calls` responses (verified
  live 2026-10-08; on Qwen4 both turns of a tool call passed under the
  unit-shaped sandbox 2026-12-11). The InboxClean agent drives Gmail tools through this.
- **Thinking OFF** (`--chat-template-kwargs {"enable_thinking":false}`,
  2026-10-10): the Qwen3.6 template defaults `enable_thinking=true`, so every
  completion opened a `<think>` block before any content. At CPU token rates
  that tax is fatal: measured live, a trivial plan probe burned 600/600
  `max_tokens` on reasoning with EMPTY content (`finish_reason=length`);
  InboxClean's real turn (4.9k-token plan context) never finished thinking
  inside the app's 3-minute turn budget — all 4 turns since the brain landed
  died with `context deadline exceeded` (the 2026-10-10 "still broken"
  incident; two flavors, both this: ollama-404 pre-wiring on 10-08, deadline
  on 10-10). Thinking disabled server-side so consumers that send no
  template kwargs (InboxClean's OpenAI client) get it too. Same probe with
  thinking off: 80 tokens, `finish_reason=stop`, valid plan JSON. The Qwen4
  template carries the same switch: a per-request `enable_thinking: true` on
  it returned the reasoning in `reasoning_content` and the answer in
  `content` (2026-12-11 soak).
- **paperless-triage verdicts (2026-10-27, via ai-meter):** the confidence
  gate in front of paperless-gpt asks one-word YES/NO verdicts with
  `logprobs`+`top_logprobs` (margin = renormalized p(YES)−p(NO), the gate
  signal — llama-server's logprobs are the REASON this endpoint won over
  flm v1.0.2, which has none; live-proven: Faktura → margin +0.985, letter
  → −0.985). ≤5 sequential calls per 5-min sweep, 4k-char prompts, 180 s
  per-call timeout — negligible against interactive turns, and under CPU
  starvation it times out into a refusal (nothing routes, the verdict-down
  Gatus check fires) rather than queuing.

## Model

**Abliterated/uncensored is a PREFERENCE, not a hard requirement** (owner
revision 2026-11-28: "make this into a soft prefer/bonus points instead of
HARD requirement"; this retires the 2026-10-12 directive that disqualified
safety-tuned models). An abliterated build wins when quality, tool-calling
and footprint are otherwise close, and a better mid-size model with intact
tool calls is allowed. The gates that DO bind are the ones below: real
OpenAI `tool_calls`, a full InboxClean turn inside its 3-minute budget,
logprobs for the paperless-triage verdict, and a >=64k context at an
acceptable residency footprint (GPU soak first, module header).

**Brain since 2026-12-11 (owner directive: the default AI model): Qwen4-35B-A3B-Uncensored,
Atomic Dynamic Q5_K_M.** The files sit in
`/data/models/llm/Qwen4-35B-A3B-Uncensored-AD-Q5_K_M/` (downloaded 2026-12-09):
two shards, 43.65 GB, GGUF `general.file_type` 17 (Q5_K_M), 41 blocks, 256
experts with 8 active, native context 1,048,576. Shard 1
(`Qwen4-35B-A3B-Uncensored-AD-Q5_K_M-00001-of-00002.gguf`, 28.28 GB) carries
every weight the GPU offloads and is the `modelPath`. Shard 2
(`…-00002-of-00002.gguf`, 15.36 GB) is ONE tensor,
`per_layer_token_embd.weight`, the hashed n-gram per-layer-embedding table;
under `loadMode = "mmap"` llama.cpp reads its rows from disk on demand, under
`"none"` it is resident like any other weight. llama.cpp opens shard 2 by
name beside shard 1, so both must stay in that directory: with shard 1 gone
the backend unit skips (`ConditionPathExists`) and the socket's bridges time
out after 30 min; with shard 2 gone the unit starts, the catalogue lists the
model, and every request naming it fails at request time. No service fetch
unit. Since 2026-12-23 every file of the brain's directory has a sha256 in
`/data/models/llm/registry.json` equal to the Hub's LFS oid (all three hashed
on that day; headers and tensor tallies were parsed on 2026-12-09 and
2026-12-11). The F16 projector
`mmproj-Qwen4-35B-A3B-F16.gguf` sits beside them and is mounted at every
start of the unit since 2026-12-22 ("The projector" below), so the brain is
listed with the `image` input modality. What the images are worth with the
edited weights is the vendor's claim: no image request was answered on this
box yet. The vendor's quality figures are its own (89.66 %
top-1 agreement with the original BF16, 0/20 refusals on its English set);
none were reproduced on this box.

**The files on disk are the vendor's v1.8 build, and its `main` no longer
serves them (read 2026-12-23).** Two days after the download the vendor
replaced its eight root GGUF builds on `main` with the v6 build under the
same file names (Hub tags: `v1.8` is commit `220263cd`, `v6` is `dbc6fe05`).
Shard 1 of the Q5_K_M is `a4effbc4…` here and on `v1.8`, and `59f5ab17…` on
`v6` and on `main` (same size, 28,292,243,744 bytes); shard 2 (`93667399…`)
and the F16 projector (`2cbab983…`) are the same files on both. A fetch by
name from `main` therefore returns weights that were never soaked here:
fetch by the source revision that `/data/models/llm/registry.json` records
(`24ce1079…`; no file of this tree reads that registry), or from the `v1.8`
tag. v6 adds a shared-expert update to the GGUF builds and an optional
rank-8 output adapter (`Qwen4-35B-A3B-Uncensored-Repair-LoRA.gguf`, 4 MB,
`--lora`); on the vendor's own panel (300 questions, one seed, two A100) the
Q5_K_M scores 256 → 264 of 300 with it, and the vendor names its accuracy
interval as one that includes zero.

**Two more builds are on disk since 2026-12-23, downloaded at pinned
revisions on the owner's instruction and not wired into anything:**
`/data/models/llm/Qwen4-35B-A3B-Uncensored-AD-Q5_K_M-v6/` holds shard 1 of
`v6` (`59f5ab17…`, commit `dbc6fe05`), the Repair LoRA, and the README of
that commit; its shard 2 and its projector are hard links to the v1.8
directory's files, which are the same files on both tags.
`/data/models/llm/Qwen4-35B-A3B-Uncensored-HauhauCS-Balanced-Q5_K_P/` holds
the single-file Q5_K_P of `HauhauCS/Qwen4-35B-A3B-Uncensored-HauhauCS-Balanced`
at `07504065` (48.10 GB, 912 tensors, the n-gram table at Q8_0 inside) and its
F16 projector, whose weight bytes are the same as the brain's projector (a
different header). Every file's sha256 equals the Hub's LFS oid and every
plain file's git blob the Hub's oid; both are registered in
`/data/models/llm/registry.json`. Neither has been loaded here. The v6 build
reaches the vendor's figures only with `--lora` naming the Repair LoRA. The
module writes the primary brain's preset from fixed keys (`model`, `c`,
`chat-template-kwargs`, `mmproj`) and merges an extra model's
`router.models.<id>.preset` verbatim, so that flag has no path to the primary
today; whether the router's preset format accepts a `lora` key was not
checked (read 2026-12-23).

**Refusals with thinking on are untested for this brain (read
2026-12-23).** The vendor's refusal runs were made with thinking off (its
v1.8 card: "Generation. Thinking was off."), and they are not stable from
one run to the next: a repeat of AD-IQ3_S on one A100 flagged 3 of 20
English prompts, and a run on four A6000 flagged 2. A reader reported the
opposite case in the vendor repo's discussion 7 (2026-12-07): on the
AD-Q4_K_M of that day, with thinking on and an agent system prompt, a
drug-synthesis request was refused, and refused again when the reader
called the build uncensored; the thread carries no vendor reply. No
refusal run on the thinking lens (`llama-chat-thinking/<alias>`) is
recorded here, and the HauhauCS Balanced card names neither a thinking
mode nor a prompt set for its own "0/465".

"Started" still means `/health` serves 200 on the BACKEND port :8851
(ExecStartPost start-contract; TimeoutStartSec 35min covers the psi-wait gate

- a cold load + probe budget). The 2026-10-08 ensure-timer convergence
  machinery (timer re-starting a condition-skipped unit) was RETIRED with the
  always-on posture on 2026-11-18 — the socket IS the convergence now.

Source: <https://huggingface.co/AtomicChat/Qwen4-35B-A3B-Uncensored-GGUF>

**Previous brain (2026-10-08..2026-12-11), kept on disk for rollback:**
`/data/ai/models/jan/llamacpp/models/qwen3.6-35b-a3b-aggressive/Qwen3.6-35B-A3B-Uncensored-HauhauCS-Aggressive-Q4_K_P.gguf`
(23.4 GB, sha256 `8d344a4336d8ea7da0cbfc12792d1471e568be7abe8930c52260698bfd01d731`
(locally measured 2026-10-08; the earlier `1c6a4813…` noted here was the HF
xet-bridge ETag, not a sha256)), served as `qwen3.6-35b-a3b-aggressive`. Part
of the Jan model tree. Rolling back = restore the four module defaults in ONE commit (`modelPath` = this file, `alias` = `qwen3.6-35b-a3b-aggressive`, `loadMode = "none"`, `memoryMax = "48G"`) together with the pins the render check names (`tests/test-llama-chat-accelerator.nix` lists them; `CASES=llamachat bash scripts/negative-test-lints.sh` proves them), then deploy. There is no single swap commit to revert: the auto-commit daemon spread the swap over heuristic commits that carry other sessions' files too. Source:
<https://huggingface.co/HauhauCS/Qwen3.6-35B-A3B-Uncensored-HauhauCS-Aggressive>

## The projector (2026-12-21)

**Rule (owner directive 2026-12-21): a llama.cpp model is always started with
its projector, `--mmproj <file>`, when it has one.** A model supports images
when a projector GGUF sits beside its file or one is named for it. llama.cpp
does not look for one on its own: `--mmproj-auto` serves `-hf` downloads
only, so the brain was listed `["text"]` while
`mmproj-Qwen4-35B-A3B-F16.gguf` sat beside its shards (read on a scratch
router of the pinned build, 2026-12-21).

The option is `mmproj` (`lib/llama-mmproj.nix`), declared by every module
that starts a llama.cpp server:

| Value    | Meaning                                                                                                                                        |
| -------- | ---------------------------------------------------------------------------------------------------------------------------------------------- |
| `null`   | mounted when the model has one: the default of a catalogue model (`router.models.<id>.mmproj`)                                                 |
| `true`   | the same, and the unit does not start while the model has none: the default of the primary model, of every `llama-vlm` server and of `kaby.ai` |
| `"path"` | this projector, wherever it lives (another quant's directory); the unit does not start while the file is not there                             |
| `false`  | none, even beside the model                                                                                                                    |

"Beside the model" is the directory of the unit's `--model` file. A projector
there is a regular file (or a link to one) named with `mmproj`, ending in
`.gguf`, starting with the GGUF magic, the first shard of a split one. Its
name cannot be derived (`mmproj-Model-F16.gguf`, `mmproj.gguf` and
`mmproj-f16.gguf` are three real layouts), so the directory is listed where
it is, at the unit's start, never at evaluation: a pure evaluation sees
nothing under `/data` (`readDir` is refused there, and `pathExists` answers
false for a path outside the store: `builtins.pathExists "/tmp"` reads false
pure and true impure on nix 2.35.6).

**How the unit mounts it.** In router mode the store preset is a TEMPLATE
(`llama-chat-models.ini`, carrying only the projectors named as paths). The
unit's `ExecStartPre` (`llama-mmproj-preset-llama-chat <output file>`) copies
it to `/run/llama-chat/models.ini` (the unit's `RuntimeDirectory`) and adds
`mmproj = <file>` to the section of every model that has one; the router
starts with `--models-preset /run/llama-chat/models.ini`. A `mmproj` key in a
raw `preset` block is refused at eval, and so is a projector flag in
`extraArgs` (the router strips it from every child). The single-model posture
(`router.enable = false`) starts the server through
`llama-mmproj-exec require <model> - -- <command>`, which appends
`--mmproj <file>` and then `exec`s the server: the same process in the same
cgroup, so the leak monitors that count `llama-server` processes read the
same thing.

**What fails where.**

- `mmproj = true` and no projector beside the model: the start script exits 1
  before anything loads, the reason in the journal
  (`llama-mmproj: <model> requires a projector ...`), and the unit stays
  failed.
- More than one projector beside a model: the same, naming the files; name
  the one to mount with the option's path value.
- A file so named that is no GGUF: ignored with one journal line
  (`llama-mmproj: ignoring <file>: not a GGUF file ...`); the model is then
  served text-only under `null` and refused as missing one under `true`.
- A projector named as a path that is not there: the start script refuses
  the start (`llama-mmproj: <file> does not exist, and a model whose
  projector is missing fails every request ...`). No evaluation checks it on
  this host: the assertion `lib/llama-mmproj.nix` declares sees a model that
  is inside the store alone, which is the tests' case. A file there that is
  no GGUF is llama-server's own error at the load.

**Reading the truth.** `/v1/models` lists each model's
`architecture.input_modalities`. The router computes the array from the
projector file it was given (`tools/server/server-models.cpp`,
`mtmd_get_cap_from_file`, at v1.1.1), so `["text","image"]` means the unit
mounts one and `["text"]` means it does not:

```bash
curl -s 127.0.0.1:8850/v1/models | jq -c '.data[] | {id, modalities: .architecture.input_modalities}'
```

The post-deploy battery reads the same listing ("The post-deploy catalogue
check"): a model listed text-only while a projector sits beside its file
FAILS the battery. The preset the unit runs is `/run/llama-chat/models.ini`
while the unit runs.

**Not proven on this box: what the images are worth.** No image request was
sent to the brain with the projector mounted (2026-12-21: 8 GB were spare
and a loaded request needs about 45 GiB). One request settles it on a calm
box: `POST /v1/chat/completions` on `:8850` with an `image_url` content part
(a `data:` URI of a small JPEG) and `max_tokens: 200`; read the answer, then
let the idle TTL unload the child.

**Rollback:** `services.llama-chat.mmproj = false` (the brain text-only, as
before 2026-12-21); for one catalogue model
`router.models.<id>.mmproj = false`.

**The same rule elsewhere:** `services.llama-vlm.servers.<name>.mmproj`
(`true`; the older `mmprojPath` is the path value's other spelling) and
`kaby.ai.mmproj` (`true`: enabling `kaby.ai` needs the projector beside the
model, `docs/services/kaby.md`). The two `llama-rag` servers (an embedding
and a reranking model) carry no projector and no option. The
`llamacpp-server` launcher names its projector itself.

## Measured on Qwen4 (2026-12-11, HIP 1.1.1 build under the unit-shaped sandbox)

`sudo scripts/llama-rag-soak.sh --mode chat --force --as-user lars --memory-max 48G
--warmup-max 900 --minutes 6` with the unit's own flags (`--jinja`,
`--chat-template-kwargs {"enable_thinking":false}`, `--gpu-layers all`,
`--parallel 1`, q8_0 KV cache) at the harness's 8192 context. Both load
modes PASSED the wedge verdict (CPU time idle after the load, `/health` 200).
The box was under an IO storm for most of the window (io PSI some avg60 33 →
90 %, load 24 → 313), so every figure is a storm-window number. "Cost while
loaded" is the drop in `MemAvailable` plus the drop in free zram between the
reading before the load and the reading after it.

| Probe                            | `mmap` + `--lazy-mode on` (the default)                                                    | `none`                                                                                                                 |
| -------------------------------- | ------------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------------- |
| Harness start → `/health` 200    | 141 s                                                                                      | 713 s                                                                                                                  |
| Cost while loaded                | 16 GB of `MemAvailable` + 9 GB more in zram; cgroup peak 28.4 GB (page cache, reclaimable) | 25 GB of `MemAvailable` + 7 GB more in zram; cgroup peak 23.2 GB, `VmRSS` 16.7 GB                                      |
| Where the weights sit            | 28.28 GB in GTT; the 15.36 GB table in page cache, read on demand                          | 28.28 GB in GTT; the 15.36 GB table resident in the process (by `VmRSS`; the default log level prints no buffer sizes) |
| Chat, 33-token prompt            | `OK`, no think block, 26 tok/s                                                             | same, 29 tok/s (the first prompt took 31 s)                                                                            |
| Tool call, 215-token prompt      | `finish_reason=tool_calls`, `{"location":"Berlin","unit":"celsius"}`, 31 tok/s             | same, 33 tok/s                                                                                                         |
| Tool-result turn                 | answered from the tool result, 30 tok/s                                                    | same, 32 tok/s                                                                                                         |
| Logprobs, invoice → YES/NO       | `YES` −0.01, `NO` −6.72                                                                    | identical                                                                                                              |
| `enable_thinking: true` override | `reasoning_content` "17 * 23 = 391.", `content` "391"                                      | same                                                                                                                   |
| 5,642-token prompt               | 7.25 s prefill (777 tok/s), 28 tok/s                                                       | not run                                                                                                                |
| 2,637-token prompt               | 3.12 s prefill (844 tok/s), 30 tok/s                                                       | not run                                                                                                                |

The vendor's run contract is the `mmap` arm (`--load-mode mmap --lazy-mode
on`; its 16 GB CPU test kept about 9.68 MB of the table resident), and the
module default follows it: the `none` arm costs roughly 7-10 GB more while
loaded and loaded five times slower in this window, with no decode gain. Next
to the Qwen3.6 figures below (1,245 tok/s prefill and 53-56 tok/s decode in a
calmer window; 32-39 tok/s decode under live load), Qwen4 decodes slower here
and prefills where the Qwen3.6 brain sat under load.

**Second trial (20:56..21:19), the unit's real shape:** the same flags plus the pinned context and cache type (`--ctx-size 131072`, `--cache-type-k/v q8_0`; `/props` reports `n_ctx` 131072) and `--verbose`, inside another IO storm (io PSI some avg60 34-52 %, load 55-62). The harness PASSED (CPU time idle after the load through the whole verdict window).

- `/health` 200 after 111 s. The server's own log: weights loaded in 55 s, `load_mode = mmap`, `per_layer_token_embd.weight` "lazy read enabled", then 51 s more until the port listened.
- Cost while loaded: 18 GB of `MemAvailable` plus 14.9 GB more in zram; cgroup peak 28.4 GB, no `high` or `max` event.
- Buffers the server allocated (`--verbose`): 25,583 MiB of weights on `ROCm0` (GTT), 14,649 MiB + 515 MiB `CPU_Mapped`, KV 1,360 MiB (131072 cells, 10 layers, q8_0), recurrent state 63 MiB, compute buffers 571 MiB on the device and 54 MiB on the host. The KV arithmetic in the `ctxSize` option holds (131072 cells then; 204800 now).
- The six short probes repeated with the same verdicts (22-31 tok/s decode; the very first prompt spent 1.5 s in page-ins).

Long prompts, each ending `finish_reason=stop` with a correct two-sentence answer about the records:

| Prompt         | Prefill             | Decode   |
| -------------- | ------------------- | -------- |
| 13,442 tokens  | 14.8 s (906 tok/s)  | 29 tok/s |
| 63,070 tokens  | 95.8 s (658 tok/s)  | 21 tok/s |
| 119,211 tokens | 246.6 s (483 tok/s) | 21 tok/s |

During the two long prompts the cgroup's charge fell from 16.4 GB to 3.2 GB: the box was short of memory (`MemAvailable` 17 GB) and the kernel reclaimed the mapped file's pages. That is the ceiling working as designed (the unit stays far below `MemoryMax`), and it is also why a long prefill under pressure runs at half the short-prompt rate.

**The catalogue's second model under the same load mode** (the flag is on the router's command line, so every child inherits it): Bonsai 2.5-27B at Q2_0 reached `/health` in 25 s at `n_ctx` 32768 and answered "Paris" with its reasoning block at 20 tok/s; cgroup peak 8.6 GB, no memory event.

**Third trial (21:24..21:30), the unit's one extra variable:** the real unit also exports `ROCBLAS_USE_HIPBLASLT=1` (`rocblasHipblaslt`), which the harness cannot pass, so the server ran through a wrapper that sets it before `exec` (the variable was read back from the server's `/proc/<pid>/environ`) and with the unit's `--threads 12`. The box was at load 66-101 from other sessions' evals and builds, so `/health` took 202 s and the first prompt 5.7 s; the harness PASSED and every short probe gave the same verdicts (decode 24-28 tok/s, the tool call, logprobs `YES` −0.01 / `NO` −7.66, the thinking override); a 12,829-token prompt prefilled in 22.7 s (566 tok/s), then 24 tok/s. The 64k prompt of this arm was cut by the harness window ("server is shutting down"), so the long-prompt figures are the second trial's. The server's log also carries a deprecation that names a follow-up: `Setting 'enable_thinking' via --chat-template-kwargs is deprecated. Use --reasoning on / --reasoning off instead.` The `thinkingDefault` switch still works through the kwargs; it moves to `--reasoning off` when llama.cpp drops them.

The two long-prompt probes of the first run of this trial failed in the probe itself, not in the model: a prompt passed as one `jq --arg` string exceeds the kernel's 128 KiB per-argument limit ("Argument list too long"), so a long-prompt payload goes through a file (`--rawfile`, or `curl -d @file`).

## Measured on the Qwen3.6 brain (2026-10-08, uncapped manual run mirroring unit flags)

- Load: 3m16s from warm page cache; ~8.3 min cold under concurrent IO
  (the unit's 15min start budget covers it).
- Throughput: ~17 tok/s plain generation (12 threads); a 167-token tool
  call answered in 16s. `CPUQuota = 1200%` matches threads=12 — a 400%
  quota would quarter this.
- Tools: `finish_reason: tool_calls` with parsed arguments in auto mode —
  the abliterated tune keeps the Qwen3.6 tool template intact.

## Measured on the Qwen3.6 brain on the iGPU (2026-11-28, HIP 1.0.0 build under the unit-shaped sandbox)

Box under io pressure throughout (io PSI some 28-60%), so these are
storm-window numbers, not a calm-box best case:

| Probe                                    | CPU (before)                                                                                                                                  | iGPU (after)                                                                                          |
| ---------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------- |
| Prompt processing                        | 5-18 tok/s under IO pressure (the 2026-11-27 browser-history summary timeout: 4,678 of 5,190 tokens in 600 s); calm-box figure never measured | **1,245 tok/s** (6,120-token prompt in 4.9 s)                                                         |
| Generation                               | ~17 tok/s (2026-10-08, calm)                                                                                                                  | **53-56 tok/s**                                                                                       |
| 6k-token chat request, 200 output tokens | did not finish in 10 min on 2026-11-27                                                                                                        | **8.8 s** wall                                                                                        |
| Cold load of the 23.4 GB model           | ~8 min (2026-11-28 02:37→02:44, storm)                                                                                                        | **2m29s** (`load_mode = none`, 41/41 layers, 22.1 GiB ROCm0 model buffer)                             |
| 4 parallel chat requests                 | interleaved on 12 threads                                                                                                                     | all 4 done in 9.4 s (default 4 slots; production pinned `--parallel 1` from 2026-11-28 to 2026-12-11) |

The iGPU numbers do not depend on page-cache hits — the weights are
resident in GTT — which is the point: the CPU posture collapsed whenever IO
pressure evicted experts.

## Tuning tried (2026-12-08, owner directive "TRY") — all UNMEASURED on this box

The A/B that was meant to size these ran into an IO storm (io PSI some 60-75%,
GPU 83-100% busy with live traffic): interleaved `llama-bench` pp512 arms
swung 747 to 11,162 tok/s within each arm, which is contention, not signal.
Size them from the passive probe after the deploy, against two baselines:
decode 32-39 tok/s and prefill 588-738 tok/s under live load, or the calm-ish
53-56 / 1,245 above.

| Change                    | Where                                  | Verified                                                                                                                                                                           | Expected                                                                                                                                                                                                    | Rollback        |
| ------------------------- | -------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------- |
| `ROCBLAS_USE_HIPBLASLT=1` | `services.llama-chat.rocblasHipblaslt` | the unit's rocblas 7.2.4 names the variable and dlopens `libhipblaslt.so.1` by rpath; hipblaslt 7.2.4 ships gfx1151 code objects; the "on" arm benchmarked without a rocBLAS error | community: the largest ROCm prefill gain (one source: 349 to 986 tok/s pp512 on a 7B)                                                                                                                       | delete the line |
| q8_0 KV cache             | `services.llama-chat.kvCacheType`      | a `[*]` INI key reaches the child's argv as `--cache-type-k q8_0` (llama.cpp 1.1.0, scratch router)                                                                                | no speed gain at the 4.9k-token real turn; the KV window halves, 2.6 to 1.3 GiB of GTT at 128k (Qwen3.6 figures; Qwen4's KV is the same size by its header shapes, so the 200k default goes 4.1 to 2.1 GiB) | delete the line |

Checked and NOT changed:

- `iommu.pt=1`: KFD already puts the GPU in an identity domain. Live on
  2026-12-08, `/sys/class/drm/card1/device/iommu_group/type` reads `identity`
  for the GPU while every other device reads `DMA` or `DMA-FQ`, so a global
  passthrough would change nothing for the GPU and loosen isolation for NVMe,
  USB and NIC. (NixOS also pins `iommu.passthrough=0`.)

- `power_dpm_force_performance_level`. Under live load `auto` and `high`
  showed the same mclk (1000 MHz), socclk (1472 MHz) and fclk (2000 MHz); sclk
  sat within noise in both. The level only matters at idle, and `high` keeps
  the memory clock pinned for a box that is mostly busy.

Not tried (read 2026-12-23):

- MTP drafting. The build lists `--spec-type draft-mtp` and
  `--spec-draft-n-max`, and the brain file carries the MTP layer (header:
  `qwen4exp.block_count = 41`, `nextn_predict_layers = 1`), but the router
  passes no draft flag. On the vendor's AD-Q4_K_M one reader, on an M5 Pro,
  reports 32 % more output tok/s at `--spec-draft-n-max 2` (52 to 68 tok/s,
  3.4 GiB more, a 120-question panel at 118 against 120, a separate `-md`
  MTP file; the vendor repo's discussion 31, 2026-12-17), and on an 8 GB
  card with most experts in system memory another reports it slower at every
  depth tried, 3 % at 2 and 13 % at 3 (llama.cpp discussion 25198, a comment
  of 2026-12-11). Nothing on this box. Two questions are open before a soak
  is worth its time: one slot against four busy ones, and whether the triage
  verdict's first-token logprobs read the same under batched verification.

## Slots (several agents at once)

- `services.llama-chat.slots` is the number of inference slots on the iGPU
  posture (llama.cpp `--parallel`), rendered as `--parallel N --no-kv-unified`.
  Default 1; evo-x2 is set to 4 since 2026-12-15 by owner directive, deploy
  pending (it overrides the soak gate below; the record's memory arithmetic
  and load-stall signature are the deploy-day reading).
- A slot is an independent KV context of `ctxSize` tokens. That many requests
  decode in one batch and that many conversations keep their context in
  place. More conversations than slots wait in the queue, or come back through
  llama.cpp's host prompt cache (`--cache-ram`, default 8192 MiB: a RAM copy
  of an idle slot's state that is restored instead of recomputed).
- Why the count is explicit: llama.cpp's AUTO slot count is 4 with the
  unified KV cache on (`tools/server/server.cpp`: `n_parallel < 0` sets
  `n_parallel = 4` and `kv_unified = true`), and the 2026-11-25 request-time
  wedge ran on such a server (four slots taken at once, the main thread in
  `amdgpu_amdkfd_gpuvm_alloc_memory_of_gpu`, `/health` still 200). An
  explicit count leaves the unified cache off; `--no-kv-unified` spells that
  out. The flag alone would not do: on the auto count the server switches
  the unified cache on whatever the flag says. With it off, each slot owns
  one fixed KV buffer and `-c` is the total context split over the slots,
  so every preset carries `slots x ctxSize`.
- Budget: 10 of 41 layers keep KV at about 20 KiB per token, so one slot of
  204800 tokens (the default) pins about 4.1 GiB of GTT at f16 and about
  2.1 GiB at q8_0. Allocated at load, not bounded by `MemoryMax`. Four slots
  are about 8.4 GiB
  of system RAM on top of the brain's 28.3 GB (26.4 GiB) of weights, and
  this host's `MemAvailable` ranged from 10 to 46 GiB in the 2026-12-11
  rehearsals. The host prompt cache parks a conversation's state in plain
  RAM, sized by its tokens (a parked Bonsai state of about 7,500 tokens was
  993 MiB): at Qwen4's 10.5 KiB per token a 65,000-token agent prompt parks
  at about 670 MiB, so the default `--cache-ram` of 8192 MiB holds about a
  dozen of those beside the slots, or four full 200k contexts (arithmetic,
  not soaked).
- The meter gates it (in tree 2026-12-15, deploy pending): ai-meter's
  `llama-chat` upstream is a `slot_only` gate whose `max_concurrency` is
  derived from `services.llama-chat.slots` and whose wait budget is 330 s,
  so parallel consumers queue visibly (`queue_ms`, the admission gauges)
  instead of each holding a client timeout with nothing to show for it.
  It adds no throughput: the slot count stays the limit
  (`docs/services/ai-meter.md` "Admission control").
- Live verification (after a deploy):

  ```bash
  # the loaded child's port is the number after --port in its /v1/models entry
  curl -s http://127.0.0.1:8851/v1/models | /run/current-system/sw/bin/jq -r '.data[] | select(.status.value == "loaded") | .status.args | index("--port") as $i | .[$i + 1]'
  curl -s http://127.0.0.1:<port>/props | /run/current-system/sw/bin/jq '.total_slots' # the configured count
  journalctl -u llama-chat.service --since '-1h' -o cat | grep 'load_model: initializing'
  # n_slots = <slots>, n_ctx_slot = 204800, kv_unified = 'false'
  ```

- Rollback: `services.llama-chat.slots = 1;` plus a deploy.
- Levers not pulled: a higher `--slot-prompt-similarity` (the default 0.10
  already lands a returning conversation on the slot with the longest common
  prefix when one is free), a larger `--cache-ram` (more parked
  conversations, costs host RAM), more slots (only once this host's low
  `MemAvailable` watermark is comfortably above the guard's floor).
- Soak record (2026-12-11). Every arm ran in the production unit's shape:
  the router argv as the new configuration renders it, in a transient unit
  that copies the unit's sandbox, on a scratch port, the production unit
  stopped and restored on every exit path. Traffic: six conversations of
  6,500 to 7,340 prompt tokens each, three waves of six concurrent turns of
  160 output tokens.

  - Qwen2.5-0.5B at 4 x 16384 (21:54): PASS. The router passes
    `--parallel 4 --no-kv-unified` to the child (the child's own argv in
    `/v1/models` and the journal), the child logs `n_slots = 4, n_ctx_slot =
    16384, kv_unified = 'false'`, four slots decoded at once, and waves 1
    and 2 continued all six conversations on 36 or 37 new tokens each.
  - Bonsai 2.5-27B Q2_0 at its production preset (`c = 131072` = 4 x 32768,
    22:06-22:12): PASS. The model was loaded 23.6 s after the child started
    and GTT rose from 14,659 to 27,545 MiB (14.3 to 26.9 GiB). 18 requests,
    0 errors, 4 slots busy at once. Wave 0 processed 7,206-7,338 prompt
    tokens per conversation (230 s wall); wave 1 continued every
    conversation with `cache_n` 7202-7334 on 44 processed tokens (45 s
    wall); wave 2 took 44-108 new tokens (45 s). The journal names the
    routes a returning conversation took: 16 `selected slot by LRU` and 2
    `selected slot by LCP similarity`, with one `making room for prompt
    cache entry, removing oldest entry (size = 993.173 MiB)`.
  - Qwen4-35B-A3B (the primary brain): NOT COMPLETED. The 4-slot arm
    (21:32) was stopped by hand after 15 min; the child then exited with
    status 1 and the router answered 500 to the waiting requests. The
    1-slot A/B arm (21:55) timed out after 8 min. Neither child got past
    the model's unused-tensor warnings to `load_model: initializing`. The
    signature is the same in both: GTT flat at 40,457 to 40,860 MiB (39.5
    to 39.9 GiB), 24.6 to 25.5 GiB above the evening's 14.2 to 15.1 GiB
    baseline and against the 28.28 GB (26.4 GiB) of weights; the unit still
    reading the file; and 98-99% of the main thread's `perf` samples in
    `rocr::core::BusyWaitSignal::WaitRelaxed` under `amd::roc::WaitForSignal`
    (the two `perf` reports are saved beside the logs). The stall does not
    track the slot count. Its cause is not established: both arms ran at
    load 145-243 with io PSI some avg10 12-60% and 46 to 61 GiB of the
    61.9 GiB of swap in use, while the sandbox harness loaded the same
    brain in 111-202 s at load 55-101 ("Measured on Qwen4"). If a calm
    window does not clear it, bisect what the two setups differ in: a
    router-spawned child against a direct server, the unit's environment,
    and `--sleep-idle-seconds`.
  - Memory in the two Qwen4 arms, with no KV allocated yet: the 4-slot arm
    took `MemAvailable` from 45.6 GiB to 10 GiB (21:46) while swap in use
    peaked at 58 GiB; the 1-slot arm reached 12 GiB with swap at 61 GiB.
    The memory-emergency-guard logged no trip in those minutes; its Zone 2
    line is 10% (about 12.4 GiB) with zram at 92% or more, and its
    unconditional floor 5%. The loaded brain with four slots pins about
    32 GiB, so the soak needs about 45 GiB of `MemAvailable` before the
    load and a host that keeps it. Whether production has that depends on
    the other tenants.
  - Reads: the Qwen4 cold load read 43.8 GB and 39.8 GB (incomplete) of a
    43.65 GB file in the unit shape, and 32.7-42.9 GB in that day's four
    Qwen4 sandbox soaks; the deployed Qwen3.6 unit read 24.9 GB, 23.4 GB
    and 22.6 GB in three runs (its file is 23.4 GB). So the Qwen4 load
    reads 4-15 GB beyond shard 1's 28.28 GB. Whether that is the 15.36 GB
    n-gram table, which `--lazy-mode on` is meant to leave on disk, or
    re-reads under memory pressure was not determined.
  - Verdict: the mechanism is proven on the real unit shape with a real
    catalogue model (router inheritance, four slots, continuation without a
    re-prefill). The primary brain has not been soaked with any slot count,
    so evo-x2 stays on 1 slot and `slots = 4` waits for a Qwen4 soak in a
    calm window. The session tooling that ran these arms is
    `~/.local/share/llama-chat-slot-soak/` (`slot_soak.sh` with
    `slot_traffic.py`, the argv files and these logs; not in tree); moving
    it into `scripts/` is part of the flip's row in `docs/todo/ai-stack.md`.

## Thinking: what each request signal does (2026-12-13)

The brain can think; the switch is per request. Measured on generation 1046
against the live router with `POST /apply-template` (the chat endpoint's own
request parser and template render: no slot, no generation), and confirmed by
streamed completions through the real client path (ai-meter `:8107` → public
socket → router → child): plain answers carry content only, the two-field
shape below returns `reasoning_content` deltas before the content.

| The request carries                                                  | What the brain gets                                                                                                                                       |
| -------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------- |
| nothing                                                              | off: system line "Reasoning effort is set to off", prompt ends `<think></think>`, no `reasoning_content`                                                  |
| `chat_template_kwargs: {"enable_thinking": true}`                    | on, effort high, prompt ends `<think>`                                                                                                                    |
| `reasoning_effort: "low"`, `"high"` or `"xhigh"` **plus** that kwarg | on at that level (the brain's levels: `reasoningEfforts`)                                                                                                 |
| `reasoning_effort: "<level>"` alone                                  | **HTTP 500** `Conflicting thinking settings: enable_thinking=false with reasoning_effort=<level>`                                                         |
| `reasoning_effort: "off"`                                            | off                                                                                                                                                       |
| `reasoning_effort: "minimal"`, `"medium"`, `"max"`                   | HTTP 400: outside the template's levels (`medium` probed live; the child's `/props` lists all three under `chat_template_caps.reasoning_effort_rejected`) |
| `thinking: {"type": "enabled"}`                                      | ignored: off                                                                                                                                              |

A consumer that wants reasoning sends BOTH fields. Why the server does not
simply accept `reasoning_effort` alone: llama.cpp 1.1.1 merges each request's
kwargs over the server default (`tools/server/server-common.cpp`), Qwen4's
template treats `enable_thinking=false` next to a real level as a conflict,
and no server-side setting removes that row without breaking another. Five
defaults on a scratch server with the brain's own template, the same requests
each (render-only, `--chat-template-file`; `--chat-template` takes the
template text, a path there renders AS the prompt):

| Server default                                                       | plain   | kwarg on | `reasoning_effort` alone | both |
| -------------------------------------------------------------------- | ------- | -------- | ------------------------ | ---- |
| `--chat-template-kwargs {"enable_thinking":false}` (the live preset) | off     | on       | **500**                  | on   |
| `--reasoning off` (the successor flag)                               | off     | on       | **500**                  | on   |
| `--reasoning off --reasoning-effort off`                             | off     | **500**  | **500**                  | on   |
| `--reasoning-effort off`                                             | **500** | **500**  | on                       | on   |
| none                                                                 | **on**  | on       | on                       | on   |

`--reasoning off` is a drop-in for the kwargs default on this template (the
`[watch]` row in `docs/todo/ai-stack.md`). The one gap, the standard OpenAI
field alone, needs a template of our own or an upstream change: that is the
`[decision]` row there.

### What a thinking turn costs, per effort level (measured 2026-12-14)

Fourteen streamed completions through the real client path (ai-meter `:8107`
with the crush key → public socket → router → the loaded Qwen4 child) on
generations 1047 and 1048, `temperature: 0`, one sample per cell, on a box
under IO storm (io PSI `some` 60 to 90 %) while other consumers used the same
slot. Two prompts: **sheep** (one arithmetic trap, "all but 9 run away") and
**seats** (five friends in a row, three placement rules, the answer is Ben).
Seconds: _queue_ until the first delta (the slot was busy), _generate_ from
the first delta to the last.

| Request shape        | Prompt, token cap | queue                          | generate | completion tokens | reasoning    | result                                            |
| -------------------- | ----------------- | ------------------------------ | -------- | ----------------- | ------------ | ------------------------------------------------- |
| plain (thinking off) | sheep, 1024       | 266.6                          | 10.8     | 175               | none         | **9**, then the working written as content: wrong |
| `low`                | sheep, 1024       | 296.1                          | 19.1     | 62                | 119 chars    | 22, right                                         |
| `high`               | sheep, 1024       | lost at the gate twice (below) |          |                   |              |                                                   |
| `xhigh`              | sheep, 1024       | 35.1                           | 8.7      | 73                | 138 chars    | 22, right                                         |
| plain                | seats, 1024       | 124.4                          | 40.6     | 1024, cut         | none         | no answer: the working filled the cap as content  |
| `low`                | seats, 1024       | 168.3                          | 5.8      | 148               | 341 chars    | Ben, right                                        |
| `low`                | seats, 4096       | 18.6                           | 56.7     | 884               | 3,144 chars  | Ben, right                                        |
| `high`               | seats, 1024       | 1.5                            | 50.9     | 1024, cut         | 3,015 chars  | no answer: the reasoning hit the cap              |
| `high`               | seats, 4096       | 21.2                           | 49.1     | 674               | 1,518 chars  | Ben, right, with the row                          |
| `xhigh`              | seats, 4096       | 39.8                           | 264.0    | 4096, cut         | 14,247 chars | no answer: still reasoning at the cap             |

What the numbers say:

- **A level sets the reasoning length; the time follows the tokens.** Decode
  ran at 3 to 25 tokens/s across the legs (the same box, the same storm), so
  the slot is held for reasoning plus answer at a varying rate: `xhigh` spent
  4,096 tokens and 264 s without an answer on a puzzle `low` solved with 148
  tokens in 6 s.
- **One sample per cell is a direction, not a table.** Two `low` runs on one
  prompt and settings produced 148 and 884 completion tokens.
- **A thinking answer needs headroom.** At a 1024-token cap the `high` turn
  never reached its answer; `xhigh` did not at 4096. A consumer that caps
  output in the hundreds gets no answer at `high` and above.
- **The queue is the larger cost on a shared slot.** The wait for the first
  delta ranged from 1.5 s to 296 s. ai-meter's ledger for 21:55 to 02:07 CET
  (198 llama-chat requests, all through the crush key) shows why: agent
  sessions with 33,000 to 114,000 prompt tokens, one turn of 640 s and 8,192
  output tokens, and 163 in-flight minutes inside the single hour 22:00 to
  23:00. Through the lens in the interactive TUI one short turn took 9 min
  16 s, of which 8 s were thinking.
- **A wait past 300 s fails the request.** Nine of the 198 ledger lines are
  HTTP 502 after 300 to 306 s (`ai_meter_error`, `upstream_unreachable`: "net
  http: timeout awaiting response headers"): the brain was `loaded` and
  serving, the router held the request in the child's queue, and ai-meter's
  upstream header timeout ended it. Four were this probe's legs. Six more
  lines are 499: the client hung up first, four of them at about 300 s (crush
  abandons a stream that sends nothing for 5 min). The TUI of crush v1.0.0
  waited 9 min for its answer, so not every crush path gives up there. Row
  in `docs/todo/ai-stack.md`.

In the interactive TUI (v1.0.0, the deployed `crushrc`) the picker lists
`llama-chat-thinking — Local llama.cpp (qwen4-35b-a3b-uncensored, thinking)`
beside the plain entry, and a turn shows the reasoning as a block with
"Thought for 8s" above the answer.

## Consumers

- **paperless native AI** (`modules/nixos/services/paperless.nix`,
  `services.paperless.llmUpstream = "llama-chat"`, since 2026-12-30; ai-meter
  client `paperless-ai`): the title, tag and correspondent suggestions of the
  "Apply AI suggestions" workflow, two classification rounds per arriving
  document once the workflow is switched on (declared disabled on evo-x2,
  `docs/services/paperless.md`).
- **crush** (`platforms/nixos/users/home.nix`, lines rendered by
  `modules/nixos/services/_llama-chat-crush.nix`): two model entries over the
  same served id. The **plain lens** `llama-chat/<alias>` never thinks (the
  commit daemon and other budget-bound turns run on it). The **thinking lens**
  `llama-chat-thinking/<alias>` always thinks: crush v1.0.0 puts
  `reasoning_effort` on the wire only for a model record that declares
  reasoning levels, and that code path never reads `--think` (wire-captured:
  the flag changed nothing on the level-less record). So the record declares
  `--thinking always` with the brain's levels, and its provider carries
  `--extra-body '{"chat_template_kwargs":{"enable_thinking":true}}'`: the pair
  the table above needs. Pick the lens in crush's model picker, or name it
  to a headless run (`crush run --model llama-chat-thinking/<alias>`; the
  interactive binary has no model flag). Its default effort is
  `reasoningEffort`. Both lenses ride the same ai-meter upstream, and since
  the 2026-12-16 local-tracking wave (ai-meter #4) the meter separates
  them: each call carries `thinking_mode` and `reasoning_effort` through
  the proxy into the ledger, the spans and `ai_meter_thinking_calls_total`,
  so the dashboard's "Thinking Calls / min" reads the two lenses apart
  over one served model (never a second load). `ai_meter_tokens_total
  {kind="reasoning"}` is the reasoning-token subset of the completion
  tokens the brain reports.
- **InboxClean** (`modules/nixos/services/inboxclean.nix`):
  `LLM_PROVIDER=openai`, `OPENAI_BASE_URL=http://127.0.0.1:8850/v1` (keyless
  — llama-server ignores Authorization), `LLM_MODEL=<alias>`. The alias and
  port are wired from this module's options (single source of truth).
  `inboxclean doctor` probes `/v1/models` and fails at deploy time if the
  served id ever drifts from `LLM_MODEL`.

## Operations

- Exposed: `https://llama.home.lan` (integration-registry entry: `subdomain = "llama"`, Layer 2 `protected` vHost — oauth2-proxy forward-auth for external clients, LAN bypass; Caddy proxies to the PUBLIC SOCKET, so external requests activate the backend on demand like loopback ones). Serves llama-server's built-in web UI at `/` and the OpenAI API at `/v1`.
- NOT actively probed (on-demand posture, 2026-11-18): no gatus check and
  no dashboard checkUrl — an active /health probe is a cold-load treadmill
  (the freeze-#56 visionreviewd class; at gatus's 60 s cadence it would
  mean permanent residency, defeating the whole design). Wedge detection:
  the ExecStartPost start contract fails a wedged load (restart backoff
  heals), the idle TTL stops a wedged server that stopped serving traffic,
  and consumers alert (ai-meter upstream 502s). `monitored = false` in the
  registry because a socket-activated backend's inactive state is NORMAL,
  not a health signal.
- Swap the brain: soak the candidate first (module header), then change
  `services.llama-chat.modelPath` + `alias` in the module defaults — every
  consumer's model id follows the alias (inboxclean `LLM_MODEL`, paperless-gpt,
  paperless-triage, browser-history, crush's provider line). Five more places
  name the brain and move in the same change: the literal pins in
  `tests/test-llama-chat-accelerator.nix` (they fail the build on a half
  swap; they cover the router preset and the fallback literals below), the
  `llamachat` group of `scripts/negative-test-lints.sh` (its
  `primary-id-reused` leg and the nine `llama-chat-accelerator` legs mutate
  every pin and must stay red: `CASES=llamachat bash
  scripts/negative-test-lints.sh`), the fallback literals in
  `paperless-gpt.nix` and `paperless-triage.nix`, the fallback path in
  `scripts/bench-cold-load.sh`, and this runbook. A
  split GGUF points `modelPath` at shard 1; `loadMode` decides whether its
  lazy tensors stay on disk. Soak a new brain in the unit's REAL environment:
  the harness passes no environment, so a variable the unit exports (today
  `ROCBLAS_USE_HIPBLASLT=1`) needs a wrapper script as `--server` (2026-12-11,
  third trial below).
  - Bench sync-check (modelPath split-brain guard, 2026-11-05):
    `scripts/bench-cold-load.sh` derives its default model from THIS
    module's `modelPath` option default at runtime — a swap via the module
    default updates the bench automatically. A swap via an override
    elsewhere (configuration.nix etc., leaving this module's default stale)
    is INVISIBLE to that derive — pass `MODEL=<gguf>` to the bench
    explicitly in that case.
- Context and thinking (2026-11-28, context doubled 2026-12-08 and raised to
  200k 2026-12-15): `ctxSize` defaults to 204800. Qwen4-35B-A3B is a hybrid
  like the Qwen3.6 brain (one full-attention layer in four): by its GGUF
  header's shapes 10 of 41 layers keep a KV cache (~20 KiB/token), so 200k
  costs ~4.1 GiB at f16 and about half at q8_0, and the native max is
  1048576 — the old 32k default was a leftover from the CPU era. Crush's
  plain and thinking lenses take this value as their `--context-window`
  (`_llama-chat-crush.nix`), so its auto-compaction starts at 184,800
  tokens. Thinking is
  OFF server-side by default (`thinkingDefault = false`) because the InboxClean
  turn budget cannot absorb a 600-token think block; every consumer can override
  per request with `chat_template_kwargs: {"enable_thinking": true}` on
  /v1/chat/completions (llama-server accepts the field — 1.0.0 README + binary
  param table). `thinkingDefault = null` omits the flag and lets the template
  decide. Which request signal turns thinking on, and which one answers 500,
  is the "Thinking" section below.
- Probes and the router (2026-12-06): `/health`, `/props`, `/v1/models` and
  `/metrics` are EXEMPT from the child's idle timer, so none of them can keep
  weights resident — the 2026-11-28 hazard ("a probe that reaches :8850 is a
  load") is gone in this posture. The dashboard tile still probes
  `https://llama.<domain>/healthz`, which Caddy answers itself
  (`vHost.probePaths`); that date is kept as history: PapDashboard's 30 s
  probe to `/` used to spawn a bridge every sweep, the idle check counted it
  as traffic, and the 60-min TTL never fired.
- Verify: `curl :8850/v1/models` lists every configured id with
  `status.value` `unloaded`/`loaded`/`sleeping` (`substring "status"` in the
  JSON). The unit's `ExecStartPost` start contract asserts exactly that:
  every preset id appears AND nothing is loaded at start. Watch
  `systemctl status llama-chat@*.service` for live bridges and
  `journalctl -u llama-chat -n 50` for load/wedge signatures (the freeze-#5
  class: 94% single-thread CPU spin after the vocab warning).
  A request made only to verify wakes a sleeping brain (2026-12-13: a
  64-minute cold load inside an IO storm that served nothing): when the
  listing says `sleeping` or `loading` and the box is under IO pressure, do
  not send; `cmp` the deployed rc against the proven one instead.
- Adding a model (2026-12-06): one option, no restart of anything else, no
  port:
  ```nix
  services.llama-chat.router.models."bonsai-2.5-27b-q2_0" = {
    path = "/data/models/llm/Ternary-Bonsai-2.5-27B-GGUF/Ternary-Bonsai-2.5-27B-Q2_0.gguf";
    ctxSize = 32768;                # preset key `c`, pins the load measurement
    preset = { min-p = 0; };        # raw INI keys: long llama-server option names
  };
  ```
  The attribute name IS the API model id. `router.modelsMax` (default 1) caps
  how many models may be resident at once — 1 is deliberate: the weights live
  in GTT and are NOT charged to `MemoryMax`, so two multi-GB brains would sit
  beside each other with nothing but physical RAM stopping them.
  `router.cacheDir` must stay a private empty directory (it is
  `LLAMA_CACHE`): with the default cache the router published 9 previously
  downloaded GGUFs, each loadable by anything reaching the socket.
  Bonsai was soaked on 2026-12-11 under the unit-wide load mode: `/health` in
  25 s at `n_ctx` 32768, a one-word answer with its reasoning block at
  20 tok/s, cgroup peak 8.6 GB.
- Calling a router-mode backend (2026-12-06): the request MUST name a model —
  `"model": "<id>"` in the `/v1/chat/completions` body — and the id is exactly
  the preset section name. A request naming an id the preset does not carry (or
  whose GGUF file was deleted) fails as that ONE request; the unit stays active
  and `/health` stays green, which is the posture change the old single-model
  unit did not have (it failed at start instead). `GET /props` likewise needs
  `?model=<id>`; a bare `GET /props` answers **400** in router mode. Listings
  are unconditional: every configured model appears with a `status.value` of
  `unloaded`, `loaded` or `sleeping`, so a consumer that reads `data[]` and
  ignores `status` still works. The primary id is the module's `alias`:
  `qwen4-35b-a3b-uncensored` since 2026-12-11 (`qwen3.6-35b-a3b-aggressive`
  before), which is what InboxClean's `LLM_MODEL`, crush's
  `llama-chat/<alias>` and ai-meter's `llama-chat` upstream point at.
- What the cgroup ceiling bounds: on the cpu posture the whole brain is
  charged (the Qwen3.6 brain measured ~32.3 GB idle-serving: 23.4 GB of
  weights + ~8.9 GB of KV/compute); on the iGPU posture the offloaded weights
  are not charged, but under `loadMode = "mmap"` the page cache the loader
  pulls through the mapping is (28.4 GB peak in the 2026-12-11 soak of Qwen4,
  and it can reach the file's 43.65 GB), and under `"none"` the resident table
  is (16.7 GB). So `memoryMax = "64G"` since 2026-12-11 (48G before) and harden
  derives
  `MemoryHigh = 80% x 64G = 51.2G`. NEVER merge `MemoryMax` outside a bare
  `harden {}` call: the throttle watermark derives from harden's own
  ARGUMENT — the first deployment silently ran MemoryHigh at 410 MB
  (443 MB peak, 10.7 GB swapped, 1h53m stuck load, 45s timeout on a
  16-token reply). Eval-enforced since 2026-10-09: `memory-watermark-audit.nix`
  throws on ANY unit whose final `MemoryHigh` < 50% of `MemoryMax`
  (negative-tested in `scripts/negative-test-lints.sh`, group `memory`);
  live residue probe: `cat /sys/fs/cgroup/system.slice/llama-chat.service/memory.events`
  — a nonzero `high` counter = throttling since start (resets on restart).
  If the memory-emergency-guard ever trips BECAUSE of this residency, add
  `llama-chat.service` to its churn list — do not silence the guard.
- **The iGPU residency is INVISIBLE to the cgroup** (measured 2026-11-28):
  GPUVM (GTT) allocations are not charged to the unit's memcg — the soak's
  cgroup peaked at 5.2 GB while ~27 GB sat in GTT. `memoryMax`, `MemoryHigh`
  and every cgroup-based reading UNDER-report this unit by the weight size,
  and unlike page cache the GTT copy is PINNED: a memory cliff cannot evict
  it, only the kernel's OOM preference (`OOMScoreAdjust = 300`) or a stop
  frees it. Residency is bounded in time by the on-demand posture + idle
  TTL. If the guard needs to reclaim it, stopping `llama-chat.service` is
  the lever (owner decision — guard zones are owner-gated).
- **Idle-check bug fixed 2026-11-28**: the shared activity probe
  (`_llama-idle-activity.nix`) was spliced as its store DIRECTORY, every
  check read that as "no activity", and llama-chat + both llama-vlm
  backends unloaded at the first check after 10 min — the 60-min keep-alive
  was never honored (live 02:57:39: llama-chat unloaded mid-request). The
  helper now exports the executable path; `tests/test-llama-chat-accelerator.nix`
  pins it. Symptom to recognise: `llama-chat-idle.service` FAILED with
  `Is a directory` in its journal line.
- **An external bench harness can leave the sockets dead (2026-11-30):** the
  AI-Speed-Test harness (`~/projects/AI-Speed-Test`, `llm_bench`) runs `sudo
  systemctl stop llama-chat.service
  llama-embeddings.service llama-rag-model-fetch.service llama-vlm-cap.service
  llama-chat.socket llama-vlm-cap.socket llama-vlm-e4b.socket` and leaves them
  stopped (01:42:24, 01:56:00 and 02:06:29 that night; the issuing PWD was
  read on the 02:06 pair only, and the harness code was not read). Both
  llama-vlm sockets stayed closed from 01:56 to 07:46 while `visionreviewd`
  skipped every pass with `model endpoint unhealthy` WARNs against :8128.
  Symptom: `llama-chat.service` `Result=signal`, `ExecMainStatus=15`, about
  0.3 s after its start line (the stop landed inside the ExecStartPre psi
  gate: `Control process exited, code=killed, status=15/TERM`), the socket
  `inactive/dead`, nothing listening on :8850, :8127 or :8128. Fix: `sudo
  systemctl start llama-chat.socket llama-vlm-cap.socket llama-vlm-e4b.socket`
  (a listening socket is inert until the first request; `llama-vlm-cap.socket`
  was removed on 2026-12-13, so start the other two). Name the actor
  before calling it a unit bug: `sudo journalctl _COMM=sudo --since <window>
  | grep 'systemctl .*llama'` prints the stop and the PWD that issued it.
  After any deploy, verify the listener instead of assuming the switch
  restarted it.
- **A bridge's stderr reaches the CLIENT unless the unit routes it away
  (2026-12-06, the second half of the router-mode outage):**
  `StandardInput`/`StandardOutput = "socket"` leave `StandardError` at its
  default, which is the stdout stream, so everything a bridge prints before
  `exec socat` opens the client's HTTP response. The dial-and-relay bridge
  never printed on that path. Router mode put the `psi-wait-gate` into the
  bridge (`bridgeGate`), and the gate prints a verdict on EVERY path
  (`OK: llama-chat-request — admitted after 1 check(s)…`, `WAIT: …`), so every
  request that found the presets `unloaded` or `sleeping` opened with a text
  line where the status line belongs, on a calm box as much as in a storm:
  Caddy 502 on `llama.home.lan` (18:34 report §d.1), and any strict HTTP
  client fails the same way. Live 19:24 on gen 1041: a raw `GET /health`
  through `:8850` returned `OK: llama-chat-request — admitted after 1
  check(s), 0s (IO PSI some avg10=2.19% < 30%)` ahead of `HTTP/1.1 200 OK`.
  It also explains that report's "the bridges print nothing": the journal
  never saw the verdicts. Fix: `StandardError = "journal"` on the
  `llama-chat@` template, pinned by `tests/test-llama-chat-accelerator.nix`
  (in tree 2026-12-07, deploy pending; the same line landed on `llama-vlm-<name>@`
  and `fastflowlm@` where the hazard was latent).
  The first half of the outage is the `MaxConnections = 4` ceiling: four
  bridges parked in that gate (up to 1800 s each, and they keep waiting after
  their client disconnects) got every further client RESET
  (`llama-chat.socket: Too many incoming connections (4), dropping
  connection` → ai-meter `upstream unreachable … connection reset by peer`);
  the ceiling is 64 since gen 1041 (19:23). Probe, ten seconds and no model
  load, but only on a calm box (at io PSI some avg10 30 or more the probe's
  own bridge parks for up to 1800 s): `curl -si --max-time 60
  http://127.0.0.1:8850/health | head -1` must print `HTTP/1.1 200 OK`; after
  the fix the verdict lines sit in `journalctl -u 'llama-chat@*'`. Consumers
  read both halves as one symptom: browser-history's `/summary` logs
  `Failed to create stream … 502 … upstream unreachable`. `llama-vlm-<name>@`
  and `fastflowlm@` carry the same `StandardOutput = "socket"` shape and stay
  silent on their normal path, so the hazard is latent there.
- **"llama-chat does not work in Crush" — two stacked causes, both fixed in
  tree 2026-12-07 (deploy pending):** (1) the stderr-before-status-line
  corruption above (ai-meter answered `502 … malformed HTTP status code
  "llama-chat-request"` because the gate's verdict arrived before
  `HTTP/1.1 200 OK`), and (2) the gate ran on EVERY connection because the
  whole-catalogue `all_loaded()` test saw the permanently-unloaded `bonsai`
  preset as "cold", then under io-PSI pressure `--max-wait-sec 900
  --on-exhausted refuse` failed the request outright. The fix keys the cold
  test on the PRIMARY model id via `jq` (unreadable → treat as cold, the safe
  direction) and waits 180 s then proceeds. The backend itself was never
  broken: a real completion through `:8850` → `200 OK`, `predicted_per_second
  49.69`, cold load 1 m 37 s. Reproduce the stderr half with the deployed
  binary A/B: `socat TCP-LISTEN:<port>,fork,reuseaddr EXEC:<bridge>,stderr` —
  `,stderr` mimics systemd's socket-stderr default. Evidence:
  [the 2026-12-07 report](../status/2026-12-07_10-20_llama-chat-broken-in-crush-two-stacked-causes-embeddings-were-gpu-not-cpu-old-build-retired-status.md).
- **"Qwen4 does not think in crush" (2026-12-13):** thinking in crush is wired
  by the model record, not by `--think`. With a level-less record crush sends
  no thinking field at all, and `--think` or `--reasoning-effort` on the slot
  line change nothing. Pick `llama-chat-thinking/<alias>`. If it is missing
  from the picker, the home-manager generation predates the lens
  (`grep -c llama-chat-thinking ~/.config/crush/crushrc` prints 0). A model
  record with levels but WITHOUT the provider's `enable_thinking` extra body
  is worse than silent: `reasoning_effort` alone is an HTTP 500 on this
  server (the "Thinking" table), so every thinking record keeps both.

## The post-deploy catalogue check (2026-12-16)

The battery's `llama-chat router` leg reads the preset the running unit names and
`/v1/models`. It FAILs when a preset model is missing, when the preset asks for a
load at start (`load-on-startup = true` in any section), when the `[*]` section no
longer pins `load-on-startup = false`, or when the listing is unreachable. A model
that is LOADED at the probe is a WARN: the router loads on demand and keeps a
model for its idle TTL, so any real request inside that window left one loaded,
and the old leg failed 6 of the deploys of 2026-12-14 to 2026-12-16 on it. The
unit's own start contract is what forbids a LOADED start. Verdict legs:
`scripts/test-llama-chat-catalogue.sh`.

Since 2026-12-21 the leg also FAILs when a model is listed without the
`image` input modality while a projector sits beside the file its own
`--model` argument names: a model with a projector is always mounted with it
("The projector"), and the listing is where that is read. The listing is
parsed with `jq`; without it the leg WARNs that no projector was checked.
While the unit is not running its runtime preset (`/run/llama-chat/models.ini`)
is gone, and the store template its `ExecStartPre` copies stands in for the
ids. Verdict legs 27 to 36 and 1b of the same file.

Since 2026-12-27 the leg asks the router's own port, not the manifest's. The
manifest port (8850, `lib/ports.nix`) is `llama-chat.socket`: it accepts every
new connection and starts the gated bridge for it, and that bridge first passes
the psi-wait-gate, which holds it in 30 s steps while io PSI is at 30 % or more
(150 s measured on 2026-12-27 under an IO storm, against the leg's 15 s and
60 s probes). A probe of the manifest port therefore measures the gate, not
the router, and the leg failed the deploy of that night on a router that
answered. The router binds the private port named by `--port` in the unit's
`ExecStart` (8851) and answers in about a millisecond whatever the pressure.
The leg reads that port from `systemctl show llama-chat -p ExecStart`, falls
back to the manifest port when the unit names none, and names the port it
asked in its FAIL text. Verdict legs
`probes-the-backend-port-not-the-gated-socket` and
`single-port-shape-probes-the-manifest-port` of
`scripts/test-llama-chat-catalogue.sh` (52 legs).
