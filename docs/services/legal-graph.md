# legal-graph (the search API and graph page over the legal-cases corpus)

**In tree since 2027-01-01, not deployed at authoring: live on evo-x2 from the first deploy that carries it.** The service form of legal-graph-ai-system (`github:LarsArtmann/legal-graph-ai-system`): a hybrid search (lexical and vector) and a graph page over a corpus of legal documents. It reads the corpus; it keeps nothing.

## How it works

| What                       | What it is                                                                                                                                                                                                                                                                                                                                                                 |
| -------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `legal-graph.service`      | `server serve --config <rendered>` on `127.0.0.1:8134` (the config names loopback; the binary listens where its config says, `cmd/server/main.go:138`). `Type=exec`: active only once `/health/ready` answered — which means the index is built. The start has five minutes (the prewarm below) and three tries in ten minutes                                             |
| `legal-graph-check-corpus` | The `ExecStartPre`: the bound corpus must hold one readable document (`.md`, `.txt`, `.html` outside a dot directory — the loader's own rule, `internal/corpus/corpus.go`), or the start fails with the reason in the journal, before the server runs. A checkout is never empty to `ls` (`.git` stays), and a corpus of other files yields no index either                |
| The corpus                 | The owner's checkout `/home/lars/projects/legal-cases`, bound **read-only** into the unit at `/run/legal-graph-corpus` (the paperless-facts roster pattern). The truth is the checkout; the index is derived. Nothing is copied into the nix store and no case of the corpus is named anywhere in this tree                                                                |
| The index                  | Built from the corpus at every start (`corpus.prewarm`), in memory: 28 to 32 s on the owner's corpus, a peak of 303 MB (measured 2026-12-31). So **a change of the corpus reaches the service with a restart of the unit** — proven in the VM test with a document added under the bind                                                                                    |
| User, state                | `DynamicUser`, no `StateDirectory`, no secret, no backup. The server writes nothing as configured: its two writers (the lexical snapshot, `corpus.store_path`; the evidence ledger, `corpus.evidence_path`) each sit behind a path option that stays empty. The snapshot could not encode one document of the corpus anyway (a UTF-8 warning at every start when it is on) |
| The address filter         | `IPAddressAllow=localhost`, `IPAddressDeny=any`: the server makes no outbound call as configured (the embedding provider is the offline `hash`; the one client, the local reranker, is made only when `corpus.rerank.base_url` is set). A reranker or an embedding endpoint on loopback would still answer                                                                 |
| Where it runs              | The flake input's root (`WorkingDirectory` = the input's store path): it serves `web/static` and reads `docs/openapi.yaml` relative to it                                                                                                                                                                                                                                  |
| Memory                     | `MemoryMax=1G`; the probe's peak was 303 MB on the real corpus. The VM test reads `MemoryCurrent` after the prewarm of its two-document fixture (18 MB), which proves the cap is not undercut, not the real figure                                                                                                                                                         |
| `legal-graph.<domain>`     | The vHost, `vHost.layer = "protected"`: forward-auth outside the LAN, the LAN trusted (the app has no sign-in; its API key guards the reload route alone and stays empty). The page is at `/legal-graph`, the API under `/api/legal-graph/`, the OpenAPI document at `/api/docs/openapi.yaml`. A local DNS name and a PapDashboard tile ("Legal Graph", Documents)         |
| The rate limit             | The API subrouter's: 60 requests a minute per client, the client address taken from the proxy on loopback (`trusted_proxies`). The search check runs every five minutes                                                                                                                                                                                                    |

## Ops

```bash
# the unit: active (running) only once /health/ready answered, i.e. the index is built
systemctl status legal-graph.service
journalctl -u legal-graph.service -n 50
# the corpus as the unit sees it (read-only; the owner's checkout)
ls /home/lars/projects/legal-cases | head
# the three checks, as gatus sends them
curl -fsS http://127.0.0.1:8134/health
curl -fsS http://127.0.0.1:8134/health/ready
curl -fsS 'http://127.0.0.1:8134/api/legal-graph/search?q=faktura&limit=1'
# the page, inside the LAN
#   https://legal-graph.<domain>/legal-graph
# a corpus change: the checkout moves first (the owner's), then the unit —
# the running index is a build of the corpus at its start
#   git -C /home/lars/projects/legal-cases pull --ff-only
#   systemctl restart legal-graph.service
```

## Traps

- **A section under 80 characters is not indexed** (the chunker's `minChunkChars`, `internal/corpus` at the locked revision): a document is one or more heading-delimited chunks, the text before the first heading is a chunk only when it is over that floor, so a short heading-less file is counted as read and found by nothing. The VM test's late document carries a heading and a longer section for that reason (its one-line form was read by the restart and indexed as nothing: `Corpus index built … documents=2` beside three files).

- **The service is not a file watcher.** The index is built once per start; a document added to the checkout is invisible until the unit restarts (the VM test: absent before the restart, found after). A `restartTriggers` cannot help: the corpus is a directory of the owner's home, not a store path.
- **A start that finds nothing to index refuses loudly, on purpose.** The check before the server counts what the loader reads, not "any file": the first version counted regular files outside `.git` and would have passed an empty-looking checkout holding only unreadable files — the server would then have answered `Corpus yielded no indexable documents` to every search. Pinned by the `nocorpus` node of the VM test (an existing, empty directory: the unit fails with the reason, and no main process ever ran).
- **`pkgs.formats.yaml { }.generate …` is not a call.** Without parentheses `.generate` applies to the empty set ("attribute 'generate' missing"); the generator is `(pkgs.formats.yaml { }).generate`. And its list items are indented by four spaces (`trusted_proxies:\n    - 127.0.0.1`): a test that pins two pins the wrong rendering.
- **`systemctl show -p BindReadOnlyPaths` lists a bind twice**, once with its normal suffix (`…:/run/legal-graph-corpus:rbind`), once plain: an exact-line reading admits one spelling and fails.
- **The VM test's shell runs with `errexit` and `pipefail`:** `curl … | grep -q` fails the writer with SIGPIPE when the body outlives grep's exit (an OpenAPI document does); bodies are read whole and matched in Python there, and a failing command whose code is the reading switches `set +e` first.
- **The second machine of a VM test boots late under a loaded host:** for its first seconds it has only loopback ("Network is unreachable"), and a refusal read from it means nothing. The test waits until the client holds an address.
