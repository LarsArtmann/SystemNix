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
  `llama-server-rocm`), `--gpu-layers all --load-mode <loadMode> --parallel 1`.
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

`/data/ai/models/jan/llamacpp/models/qwen3.6-35b-a3b-aggressive/
Qwen3.6-35B-A3B-Uncensored-HauhauCS-Aggressive-Q4_K_P.gguf` (23.4 GB,
sha256 `8d344a4336d8ea7da0cbfc12792d1471e568be7abe8930c52260698bfd01d731`
(locally measured 2026-10-08; the earlier `1c6a4813…` noted here was the HF
xet-bridge ETag, not a sha256), completed 2026-10-08 — the April download had been
interrupted). Part of the Jan model tree; no service fetch unit. If the
file is missing the backend unit skips (`ConditionPathExists`) and the
socket's bridges time out after 30 min — the model file is the one
external dependency. "Started" still means `/health` serves 200 on the
BACKEND port :8851 (ExecStartPost start-contract; TimeoutStartSec 35min
covers the psi-wait gate + a cold 23.4 GB page-in + probe budget). The
2026-10-08 ensure-timer convergence machinery (timer re-starting a
condition-skipped unit) was RETIRED with the always-on posture on
2026-11-18 — the socket IS the convergence now.

Source: <https://huggingface.co/HauhauCS/Qwen3.6-35B-A3B-Uncensored-HauhauCS-Aggressive>

## Measured (2026-10-08, uncapped manual run mirroring unit flags)

- Load: 3m16s from warm page cache; ~8.3 min cold under concurrent IO
  (the unit's 15min start budget covers it).
- Throughput: ~17 tok/s plain generation (12 threads); a 167-token tool
  call answered in 16s. `CPUQuota = 1200%` matches threads=12 — a 400%
  quota would quarter this.
- Tools: `finish_reason: tool_calls` with parsed arguments in auto mode —
  the abliterated tune keeps the Qwen3.6 tool template intact.

## Measured on the iGPU (2026-11-28, HIP 1.0.0 build under the unit-shaped sandbox)

Box under io pressure throughout (io PSI some 28-60%), so these are
storm-window numbers, not a calm-box best case:

| Probe | CPU (before) | iGPU (after) |
| ----- | ------------ | ------------ |
| Prompt processing | 5-18 tok/s under IO pressure (the 2026-11-27 browser-history summary timeout: 4,678 of 5,190 tokens in 600 s); calm-box figure never measured | **1,245 tok/s** (6,120-token prompt in 4.9 s) |
| Generation | ~17 tok/s (2026-10-08, calm) | **53-56 tok/s** |
| 6k-token chat request, 200 output tokens | did not finish in 10 min on 2026-11-27 | **8.8 s** wall |
| Cold load of the 23.4 GB model | ~8 min (2026-11-28 02:37→02:44, storm) | **2m29s** (`load_mode = none`, 41/41 layers, 22.1 GiB ROCm0 model buffer) |
| 4 parallel chat requests | interleaved on 12 threads | all 4 done in 9.4 s (default 4 slots; production pins `--parallel 1`) |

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

| Change | Where | Verified | Expected | Rollback |
| ----- | ----- | -------- | -------- | -------- |
| `ROCBLAS_USE_HIPBLASLT=1` | `services.llama-chat.rocblasHipblaslt` | the unit's rocblas 7.2.4 names the variable and dlopens `libhipblaslt.so.1` by rpath; hipblaslt 7.2.4 ships gfx1151 code objects; the "on" arm benchmarked without a rocBLAS error | community: the largest ROCm prefill gain (one source: 349 to 986 tok/s pp512 on a 7B) | delete the line |
| q8_0 KV cache | `services.llama-chat.kvCacheType` | a `[*]` INI key reaches the child's argv as `--cache-type-k q8_0` (llama.cpp 1.1.0, scratch router) | no speed gain at the 4.9k-token real turn; the 128k KV window halves, 2.6 to 1.3 GiB of GTT | delete the line |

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


## Consumers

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
- Swap the brain: change `services.llama-chat.modelPath` + `alias` (the
  inboxclean `LLM_MODEL` follows automatically) — e.g. the dense 27B
  sibling. A new model re-runs the GPU soak first (module header).
  - Bench sync-check (modelPath split-brain guard, 2026-11-05):
    `scripts/bench-cold-load.sh` derives its default model from THIS
    module's `modelPath` option default at runtime — a swap via the module
    default updates the bench automatically. A swap via an override
    elsewhere (configuration.nix etc., leaving this module's default stale)
    is INVISIBLE to that derive — pass `MODEL=<gguf>` to the bench
    explicitly in that case.
- Context and thinking (2026-11-28, context doubled 2026-12-08): `ctxSize`
  defaults to 131072. Qwen3.6-35B-A3B is a hybrid linear-attention MoE (3 of 4
  layers are linear), so only 10 of 40 layers keep a KV cache (~20 KiB/token):
  128k costs ~2.6 GiB and the native max is 262144 — the old 32k default was a
  leftover from the CPU era. Thinking is
  OFF server-side by default (`thinkingDefault = false`) because the InboxClean
  turn budget cannot absorb a 600-token think block; every consumer can override
  per request with `chat_template_kwargs: {"enable_thinking": true}` on
  /v1/chat/completions (llama-server accepts the field — 1.0.0 README + binary
  param table). `thinkingDefault = null` omits the flag and lets the template
  decide.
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
  in GTT and are NOT charged to `MemoryMax`, so two 23.4 GB models would sit
  beside each other with nothing but physical RAM stopping them.
  `router.cacheDir` must stay a private empty directory (it is
  `LLAMA_CACHE`): with the default cache the router published 9 previously
  downloaded GGUFs, each loadable by anything reaching the socket.
  Bonsai is configured but **not yet soaked** on this box.
- Calling a router-mode backend (2026-12-06): the request MUST name a model —
  `"model": "<id>"` in the `/v1/chat/completions` body — and the id is exactly
  the preset section name. A request naming an id the preset does not carry (or
  whose GGUF file was deleted) fails as that ONE request; the unit stays active
  and `/health` stays green, which is the posture change the old single-model
  unit did not have (it failed at start instead). `GET /props` likewise needs
  `?model=<id>`; a bare `GET /props` answers **400** in router mode. Listings
  are unconditional: every configured model appears with a `status.value` of
  `unloaded`, `loaded` or `sleeping`, so a consumer that reads `data[]` and
  ignores `status` still works. Consumer ids did not change — the primary id
  stays `qwen3.6-35b-a3b-aggressive`, which is what InboxClean's `LLM_MODEL`,
  crush's `llama-chat/<alias>` and ai-meter's `llama-chat` upstream already
  point at.
- The 23.4 GB expert pool lives in page cache (charged to the unit on a
  cold cache); measured idle-serving footprint ~32.3 GB (weights + ~8.9 GB
  anon KV/compute), so `memoryMax = "48G"` and harden derives
  `MemoryHigh = 80% x 48G = 38.4G`. NEVER merge `MemoryMax` outside a bare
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
  (a listening socket is inert until the first request). Name the actor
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
