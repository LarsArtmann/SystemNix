# Cybereason's in-memory evidence graph, and how it applies across this estate

**Date:** 2026-12-28. **Status:** research record, no code changed.
**Question:** which Darknet Diaries episode and which product built a "continuous evidence collection system with an in-memory graph database on top for analytics", what is the architecture, and how would it apply to SystemNix and the sibling projects?

## Answer in one line

**Cybereason** — Darknet Diaries **Episode 89, "Cybereason - Molerats in the Cloud"**, published 2021-04-06. The episode's founder interview is **Lior Div, CEO and co-founder**: endpoint sensors collect data unfiltered in real time, a cloud "in-memory graph processing technology" builds a graph of every process and connection as the data flows, deviations become **evidence**, evidence correlates into **suspicions**, and suspicions correlate into **malicious operations (Malops)**.

Note: the episode is a sponsored episode ("This episode is sponsored by Cybereason"), so every architecture claim below is the founder's own account in the transcript, not an independent measurement.

## The architecture in the founder's words

Transcript: `https://darknetdiaries.com/transcript/89` (downloaded and read 2026-12-28; quotes verbatim).

| Stage      | Quote                                                                                                                                                                                                                                          |
| ---------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Collection | "we know how to collect data from each and every one of those system in real time. We collect all the data, unfiltered, send this data into our Cloud architecture"                                                                            |
| Graph      | "there we're running the graph processing in real time … building the network of relationship between everything to everything … Think about it as a big graph that we're basically painting while the data is flowing"                        |
| Evidence   | "every deviation from abnormality, we know how to identify and we call it evidence … the system is collecting endless amount of evidence as the data flows through the system"                                                                 |
| Suspicion  | "try to evolve the evidence to suspicions, basically to correlate multiple evidence together to a suspicion"                                                                                                                                   |
| Operation  | "Once there is enough suspicions, then we collect them and correlate them to a malicious operation."                                                                                                                                           |
| Full story | "when Cybereason is triggering hey, there is a malicious operation right now and we stopped it, we can tell the full story of what's happened"                                                                                                 |
| Method     | "it's not about the malware; it's about the Malop that you want to find. It's not about the gun; it's about the people that's using the gun." — detection is operation-centric: anticipate the attackers' many steps and collect at every step |
| Build time | "between 2012 to May 2015, we invested heavily of building a new technology. This is a in-memory graph processing technology, that this is kind of the secrets behind Cybereason"                                                              |

Two examples of evidence Div gives: a process that usually talks to N processes starts talking to more (deviation); two computers that normally never talk start talking (relation deviation). Both are properties of the graph, not signatures of a file.

## The pattern, generalised: the evidence graph

Strip the product and seven stages remain. Each stage names whether it is a **fact** (journaled, immutable) or **derived** (recomputable, disposable):

| Stage | What it does                                                                   | Journaled or derived              |
| ----- | ------------------------------------------------------------------------------ | --------------------------------- |
| 1     | Collect raw observations continuously, unfiltered                              | journaled (the events/log)        |
| 2     | Normalise observations into entities and relations                             | derived over the journal          |
| 3     | Project the entities and relations into a live graph                           | derived, rebuildable              |
| 4     | Compare against per-entity and per-relation baselines; deviations are evidence | derived                           |
| 5     | Correlate evidence sharing entities or a time window into suspicions/findings  | derived (a hypothesis)            |
| 6     | Record a human or automated verdict on evidence/finding                        | journaled (the only durable call) |
| 7     | Reconstruct "the full story" by traversing the graph and the journal           | a query                           |

The data model is five shapes:

```text
EntityRef   kind + id         contact:01J…, company:…, service:forgejo, host:evo-x2, document:41, account:BANK-PLN
Relation    from, kind, to    with a validity window (valid_from, valid_to)
Evidence    subject, rule, observed_at, window, score, provenance (event ids / row refs), baseline
Finding     evidence set, state (open, acknowledged, confirmed, dismissed), story (subgraph + timeline)
Verdict     journaled command/event naming the evidence or finding id and a reason
```

Rules that keep it honest (each one is a trap already met in this estate):

- **The journal is the truth; the graph and evidence are derived.** Rebuilding from the journal must be a supported path, never a migration. CRM's identity-evidence vertical already states this: a correlation is a hypothesis and is never journaled; the owner's verdict is the journaled fact.
- **Evidence always carries provenance and the baseline it deviated from.** An evidence row without the event ids it came from cannot be reviewed and will be dismissed as noise.
- **Hypotheses are not facts.** Only verdicts (confirm, dismiss, waive, acknowledge) are events. This is the CRM `evidence.verdict_recorded` / `verdict_cleared` pattern, and the journal's `exception` waiver pattern.
- **Deviation needs a baseline on relations too**, not only on values: new counterparty, new called number, new app, degree growth. Most of the value in this estate is relational.
- **Entity resolution is evidence, not truth.** A shared e-mail address is a hypothesis; "same person" is a verdict (CRM's strong/weak distinction).
- **The engine is not the lever.** CRM's 2026-12-01/02 bench (its `docs/agent/ARCHITECTURE.md`, "Graph bench + traversal plan defect" and "Graph storage verdict") measured every graph question in single-digit milliseconds on SQLite and on Dgraph, and found the real levers were a bad SQLite traversal plan and the durability tier. No new graph database is justified by these workloads.

## What the estate already has

Most of the listed repositories are already event-sourced or log-backed, so stages 1 and 6 exist in substance. What is generally missing are stages 3 to 5 and a shared vocabulary for them.

| Repo            | Truth (stage 1)                                                                        | Derived today                           | Graph bits today                                                 | Evidence bits today                                  |
| --------------- | -------------------------------------------------------------------------------------- | --------------------------------------- | ---------------------------------------------------------------- | ---------------------------------------------------- |
| SystemNix       | Nix registry, `integration-manifest.json`, journals, deploy logs, Gatus sqlite, SigNoz | read models, textfile metrics, checks   | declarative service registry (not projected as a graph)          | Gatus alerts, smoke `STANDING` streaks, guard trips  |
| go-cqrs-lite    | event journal per consumer                                                             | metaengine projections                  | metaengine graph ADT, `system.CausalEdges()`, `metadata.Tracing` | none (correctly — it is a library)                   |
| cqrs-htmx       | consumer journals                                                                      | HTMX views, `adminui` audit page        | none                                                             | audit log UI                                         |
| crm             | event journal                                                                          | projections, `evidence-verdicts`        | `relation-graph` Graph ADT, `relation.network` query             | identity evidence points + journaled verdicts        |
| CV              | event store                                                                            | funnel read models, monitoring          | `internal/graphvocab` over go-graph-rag                          | dead portals, funnel ages                            |
| paperless-facts | `ledger.jsonl` + corpus snapshot                                                       | readings, goldscore                     | none                                                             | extraction rows                                      |
| bank-sync       | event journal (BalanceSync, ProfileFeed)                                               | metaengine read models, entity registry | implicit (account, entity, counterparty)                         | ProfileFeed fingerprints, sync failures              |
| journal         | double-entry journal (immutable)                                                       | ledgers, trial balance, VAT             | entry, posting, source, match, document links                    | `evidence_link.go`, match tiers, exceptions, waivers |
| monitor365      | DuckDB event store                                                                     | projections, analytics crate            | none                                                             | anomaly events, correlation engine                   |
| pbx-artmann     | CDR `Master.csv`, mail, SMS, recordings                                                | routing page, webphone views            | rendered dial-plan hop chain                                     | `docs/evidence/` capture probes                      |

## Project-by-project application

### SystemNix and the logging/monitoring stack

**What exists.** The service registry is already a declarative graph: `services.catalog`, `services.integration` (unit, vHost layer, checks, backup, OIDC client, OTEL coverage, dashboard tile) and `lib/ports.nix` merge into `/etc/systemnix/integration-manifest.json` (`lib/integration-manifest.nix`). On the runtime side: Gatus keeps `endpoint_events`, `endpoint_results` and `endpoint_uptimes` in its sqlite; `system-health` emits unit-state and memory flags; the memory guard journals trips; deploys write `/var/log/systemnix-deploys/`; the post-deploy battery reports `STANDING` streaks; backups publish `backup_healthy`; SigNoz holds logs, metrics and traces; Parca holds profiles; kdump holds crash evidence.

**Graph.** Nodes: host, service (registry entry), systemd unit, port, vHost, DNS name, OIDC client, secret, mount/subvolume, backup dataset, check, timer, deploy, generation, package/FOD. Edges: host → unit/service, service → port, vHost → unit and auth layer, check → URL/port, service → OIDC client, backup → dataset, mount → subvolume, deploy → tree rev → generation, timer → unit, secret → consumer. The registry already implies most of these edges; the missing part is exporting them as an entity/edge list beside today's service-centric manifest, and adding the runtime edges (mount boundaries, `RequiresMountsFor`, unit `After=`/`Wants=`, DNS → host).

**Evidence → suspicion → finding.** Evidence: a Gatus transition, a failed unit's `ExecMainStatus`, a guard trip, a deploy refusal or exit code, a stale backup, a stale journal, a standing battery failure, a missing check for a web-facing service, a stale FOD. Suspicion: evidence sharing an upstream node in a window — e.g. one detached mount produces unit failures on every unit that requires it and eight red Gatus checks; the graph collapses them into one finding whose cause node is the mount. This is the direct analogue of the episode's "correlate multiple evidence together": cascade root cause is a graph reachability query. Finding: an incident record (cause node, affected closure, timeline, remediation pointer).

**First step.** Extend the manifest builder with an edge list generated at eval time from the same registry inputs (no second source of truth), and add a read-only CLI/script that ingests Gatus `endpoint_events` plus unit failures from the existing textfile collector into evidence keyed by entity. Prove it with a fixture: a synthetic mount failure must collapse eight red checks into one finding naming the mount. Nothing new runs as a daemon until that fixture passes.

### go-cqrs-lite: system, metadata, metaengine, graph

**What exists.** `metadata/v4` already carries the provenance chain on every command, query and event: `Tracing{CorrelationID, CausationID, UserID, RequestID, ActorID}`. `system/v4` exposes `CausalEdges()` — the declared command → event causal graph of an application. `metaengine` owns the graph ADT (edges and nodes in collections such as `meta_graph_edges`) across many engines (SQLite, DuckDB, PostgreSQL, MySQL, Dgraph, badger, bbolt, iroh, bigtable). `graph/v4` is deprecated in favour of metaengine auto-projection (ADR-0123).

**What is missing for the evidence graph.** (1) A shared **evidence shape** (`EntityRef`, `Evidence`, `Finding`) that consumers do not each reinvent: today CRM hand-rolls the concept and the journal has `evidence_link.go`, paperless-facts has ledger rows, and none share a type. (2) A graph projection path that is safe: CRM's bench filed go-cqrs-lite#167 (both SQLite traversal CTEs plan with `meta_graph_edges` outer when the table has no statistics; 1.65 s CPU for a 662-row depth-1 answer through the API against single-digit ms with `ANALYZE` or a hinted join), and found the engines disagree on directed depth-2 semantics (SQLite out-only, Dgraph symmetric) — the fix must land before typed-edge work. (3) An **in-memory graph engine** option: today all engines are persistent stores; the episode's distinctive property ("painting a graph while the data is flowing") is a bounded in-memory adjacency graph rebuilt from the journal and updated from the bus, used for per-event deviation checks, not a replacement store.

**First step.** Define the evidence/finding types and one reference derivation in a small package (or `system`/`metaengine` shapes), with the rule that evidence is derived and only verdicts are commands. Land #167 upstream in parallel. Verification: unit tests on the derivation; the CRM graph bench rerun showing single-digit ms with the fix.

### cqrs-htmx (dashboards)

**What exists.** `adminui` with an audit log UI (`auditlog`, `audit.templ`), dashboard handlers and an appkit-backed HTTP surface.

**Application.** This is where the evidence graph becomes visible to a person: an evidence badge and list component, an entity "story" page (entity header, timeline of evidence, graph pane), and a generic graph view. CRM's server-side deterministic SVG layouts (`layoutNetwork` circle and `layoutEgo` BFS rings) are the model: no browser graph library is needed for the estate's graphs.

**First step.** Lift CRM's identity-evidence panel and its network layout into reusable `adminui` components; one component test each.

### crm

**What exists.** The closest repo to the pattern already. `internal/domain/evidence` plus `app.IdentityIndex`: evidence points (e-mail, phone of eight digits or more, LinkedIn) derived from contact views; correlation of two contacts sharing a point is a hypothesis (strong for e-mail/LinkedIn, weak for phone); the verdict is journaled (`evidence.verdict_recorded`, `verdict_cleared` with a required reason for `different_people`); read model `evidence-verdicts`; UI panel and `/identity` view. Relations have a `relation-graph` metaengine Graph ADT projection and `relation.network` traversal, but per the project's own 2026-12-01 note `meta_graph_edges` held 0 rows live while roughly 21,000 relations live as fields (`works_at`, `deal_at`, `deal_person`, `child_of`).

**Application.** Finish what is started: project the field relations into the graph (after #167), then grow evidence beyond identity — stale contact (no interaction for N days), conflicting field values from two sources, deal stagnation, and a positive finding such as a warm-intro path between the owner and a target company (traversal). Suspicion: multiple evidence rows on the same company cluster (same domain, same address, two contacts) become a merge candidate; verdict buttons already exist as the model.

**First step.** Land #167, then one new non-identity evidence kind with a failing-first test, then the story page.

### CV

**What exists.** Event-sourced funnel store (7,672 events and 1,115 streams in the 2026-11-25 cutover check); `internal/graphvocab` declares the knowledge-graph vocabulary over go-graph-rag: node kinds `job`, `company`, `skill`, `project`, `cv`, relations `at`, `requires`, `prefers`, `uses`; a dead-portal list and monitoring surfaces.

**Application.** The graph already has a vocabulary; evidence can be derived from the funnel: ghosting (a qualified send with no reply for N days), a role reposted after rejection, a company's hiring page changed, a qualification score that diverged from outcome, a dead portal. Findings: "this company has ignored N qualified sends" (stop investing), "this contact changed employer" (re-engage, cross-linked to the CRM person entity), "this portal has served dead postings for N days". Evidence rule changes must be measured against the north-star and efficiency metrics, not added as noise.

**First step.** Emit evidence rows for time-in-stage and ghosting from the existing events; index the graphvocab nodes and edges so `at`/`requires` traversals answer from the store.

### paperless-facts

**What exists.** A derived ledger (`ledger.jsonl`, one row per document and reading), a corpus snapshot, a company roster, the extract pipeline for the seven accounting questions, `goldscore`, a sweep and a report API.

**Application.** Each ledger row is already an observation with provenance (document, page, extractor). Evidence: two sweeps disagree on a field, low or golden-mismatched confidence, a missing required field, a party absent from the roster, a duplicate invoice number, an IBAN or amount that deviates from that vendor's history. Graph: party → document → fact → amount → invoice number → bank account, with entity refs matching journal and bank-sync (invoice number, bank fact, document id). Findings: duplicate claim, changed vendor IBAN (payment-fraud signal), new vendor with a large amount.

**First step.** Derive a small entity/edge export from the ledger in pure Go, query it with SQLite/DuckDB, and ship one evidence rule (duplicate invoice number) with a test on fixture rows.

### bank-sync

**What exists.** Event-sourced on the go-cqrs-lite `system` root: the `BalanceSync` aggregate, and since ADR-026 the `ProfileFeed` aggregate, whose decider keeps a SHA-256 fingerprint per row and emits an event only for new or changed rows, with separate surfaces that fail independently; a legal-entity registry maps balance → entity; there are paperless upload ledgers and a Prometheus bridge.

**Application.** `ProfileFeed` is a ready-made evidence producer: a new recipient, a changed activity row, a new transfer are first-seen and changed-row evidence with provenance. Add amount deviation per counterparty (windowed baseline), duplicate charge in a short window, and ageing unmatched transactions. Graph: entity → account → transaction → counterparty/recipient, plus transaction ↔ paperless document and transaction ↔ journal entry via postings. Findings: subscription creep, duplicate debit, unexplained outflow.

**First step.** Project counterparties as entities with an edge per transaction and emit first-seen evidence; feed the same rows to the journal's exception queue instead of a second inbox.

### journal

**What exists.** The closest thing to a proof that the pattern is already native: entries and postings are immutable; entries carry source refs (`source_ref.go`) and evidence links (`evidence_link.go`); the matcher has scored tiers (0 bank charge, 1 reference, 2 counterparty+amount+window, 3 proposal for confirmation); unexplained facts are exceptions that block period close unless waived with a mandatory reason (an audit event); confirmations and close are journaled.

**Application.** Read the books as an evidence graph: entry → postings → accounts; entry → source refs (bank fact, invoice, document); match → fact + AR item + allocation; verdicts are the existing confirm, waiver and close. Queries: "the full story of this posting" (entry → sources → documents → matches → verdicts), "all low-tier matches awaiting a human", "every exception ageing past N days". Evidence: low-tier proposals, rate changes from legalrules, duplicate settlements, residual over rounding.

**First step.** Give `evidence_link.go` a shared `Evidence`-shaped record and expose the story traversal as a read query; test it on a seeded entry.

### monitor365

**What exists.** Rust event-sourced activity monitor: collectors → segment-buffer → server → DuckDB; `analytics` holds `anomaly_detection` (3-sigma per-app usage, emitting `AnalyticsAnomaly`), `correlation_engine`, `behavioral_clustering`, `policy_violations`, `deep_work`, `sleep_detection`; a Leptos UI and a widget SDK.

**Application.** This is the personal version of the same product. Graph over DuckDB: person/tenant → device → app/window → project; session → location; usage overlap between people. Evidence: the anomalies the crate already emits plus relational deviations (first-ever app for the user, new device, new location, unusual app sequence). Finding: "new app + new location + clipboard write in one session" or "work on project X at 03:00".

**First step.** SQL views over DuckDB that materialise edges from existing events; add one relational evidence rule and one widget via the UI SDK.

### pbx-artmann

**What exists.** FreeSWITCH CDRs (`Master.csv`, named in the domain language as the irreplaceable data), Telnyx webhook/messaging bridge, Stalwart mail, webphone history/voicemail/directory, the rendered routing page (the exact hop chain of every inbound number) and a `docs/evidence/` directory of probe captures.

**Application.** Graph: DID → trunk → extension → person; call legs; SMS ↔ DID ↔ person; the routing hop chain is already rendered, hence already a graph; recording/voicemail ↔ call; mail threads ↔ DID/domain; contacts cross-linked from CRM. Evidence: first-time caller or callee, new international or premium destination, night-hour calls, duration/frequency outliers per extension, registration from a new IP, SIP auth-failure spikes, SPF/DKIM/DMARC failures on inbound mail, new sender domain. Findings: toll fraud (the original PBX hack — literally the subject of Darknet Diaries episode 1), a compromised extension, a spoofing campaign.

**First step.** Import `Master.csv` into call/extension/destination nodes and edges, baseline per extension, and add one new-destination rule with a fixture CDR.

### The rest of the estate (worth it, lower priority)

| Project                        | Graph                                                   | Evidence worth deriving                                             |
| ------------------------------ | ------------------------------------------------------- | ------------------------------------------------------------------- |
| ai-meter                       | client → upstream → model, from the ledger JSONL        | spend spike per client, error streak, quota window near exhaustion  |
| Hydra CI                       | repo → jobset → evaluation → job                        | repeated evaluation error across jobsets (shared root cause)        |
| ciview / Forgejo               | repo → workflow → run                                   | red runs grouped by shared cause (token expiry, fetch failure)      |
| home-assistant                 | entity graph, sleep witnesses (phone, desk)             | energy deviation per plug, presence and sleep verdicts (already)    |
| llama-chat / llama-rag         | model → unit → client                                   | checkpoint `finish_reason=length` rate, load and start-contract lag |
| dnsblockd                      | client → domain → list → decision                       | unexpected block (the whole-TLD row class), new-domain spikes       |
| touchbase                      | person → occasion → touchpoint → letter → Pingen status | unanswered letter, cadence due, unconfirmed address                 |
| business-networking (`bn`)     | person → employer → shared connection, from two CSVs    | employer change, warm-intro path, birthday soon (already today)     |
| browser-history, activitywatch | overlap with monitor365                                 | merge vocabularies rather than build a second graph                 |

## Action plan, in Pareto order

**Phase 0 — shared vocabulary (one place, small).** Define `EntityRef`, `Evidence`, `Finding` once (go-cqrs-lite), state the derived-vs-journaled rule in its doc, land #167 and document the directed-vs-symmetric traversal semantics; lift the evidence panel and network layout into cqrs-htmx. Verification: unit tests in the library, one component test, the CRM bench rerun.

**Phase 1 — CRM as the proving ground.** Project field relations into the graph, add one non-identity evidence kind, one correlation rule and the story view. Verification: a failing-first test per rule, a query that answers in single-digit ms on the real corpus, a labelled pair flagged from evidence rather than from a hand query.

**Phase 2 — SystemNix fleet graph.** Emit the edge list from the existing manifest inputs at eval time; ingest Gatus events, unit failures, guard trips, deploy outcomes and backup freshness as evidence keyed by entity; correlate by dependency closure for cascade root cause. Verification: fixture test collapsing a synthetic mount failure into one finding; live read of the Gatus sqlite; no new daemon.

**Phase 3 — the financial chain.** paperless-facts → bank-sync → journal share entity refs (company, document, invoice number, bank fact, entry); derive duplicate, new-counterparty and unmatched evidence; expose the story-of-a-posting query. Verification: property/fixture tests on seeded rows and one read against real data.

**Phase 4 — pbx-artmann and monitor365.** CDR graph and toll-fraud evidence; DuckDB graph views and relational evidence in monitor365. Verification: fixture CDR and a seeded DuckDB event set.

**Phase 5 — the tail.** ai-meter, Hydra/ciview, home-assistant energy, llama-* checkpoint truncation, dnsblockd, touchbase, bn. Adopt only when an existing question is currently answered by a manual grep.

## What would prove it paid off

- Time-to-root-cause for a cascade incident measured in one finding rather than N red checks (the mount-detach class).
- Number of new databases introduced: zero.
- Graph rebuild from the journal completes in minutes, proving the derived/disposable rule.
- A verdict button exists for every evidence kind that reaches a human, so decisions are journaled rather than lost in a chat.

## Anti-goals and failure modes

- **No graph database by default.** Run the bench first; the estate's corpora are small, and CRM's numbers say the engine is not the lever.
- **No evidence as alerting.** Gatus and SigNoz own paging; an evidence rule pages nobody until proven.
- **No evidence without provenance and baseline.** Otherwise nobody can review a false positive.
- **No hypotheses in the journal.** Only verdicts are events (CRM and journal both already follow this).
- **No giant cross-repo ontology.** Per-repo vocabularies linked by `kind+id` refs, only where a real join exists (person and company between CRM and CV; document, invoice and bank fact across the financial three).
- **No personal data in a fleet-wide graph.** People-side repos (CRM, monitor365, pbx) keep evidence local; cross-repo links carry entity refs and counts, not payloads.
- **No unfiltered collection of new data just because the pattern allows it.** Every collector here already has a privacy and retention contract; the pattern adds joins, not new surveillance.

## Open questions

- Which module owns the evidence shape: a new `evidence/v4` module or shapes inside `system/v4` and `metaengine`?
- Does the in-memory graph engine belong in metaengine or is it an application-level adjacency structure over the journal?
- Where does the fleet graph live: an evaluated JSON from Nix plus a small query CLI, or a small read-only service?
- Which consumer builds the first story view: the CRM contact page or the SystemNix incident triage?

## Open-source neighbours (added 2026-12-28)

No open-source product is Cybereason's whole loop. The distinctive part — unfiltered real-time endpoint collection, a live in-memory graph of every process and connection relation, and Malop-level correlation — is proprietary. What is open is strong pieces of each stage; the closest single products are graph-centric analytics inside one domain. Licences and repository facts were read from the GitHub API and the repositories' own LICENSE files on 2026-12-28.

### Closest in shape: collected sources -> graph -> findings

| Project                                              | Licence                            | What is close                                                                                                                                  | What is missing vs Cybereason                                                                                     |
| ---------------------------------------------------- | ---------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------- |
| Cartography (lyft/cartography)                       | Apache-2.0                         | "pulls infrastructure assets and their relationships into a Neo4j graph database" (repo description); many source intakes; Cypher path queries | cloud, Kubernetes and SaaS configuration, not continuous endpoint events; no per-relation live deviation baseline |
| BloodHound Community Edition (SpecterOps/BloodHound) | Apache-2.0                         | identity graph in Postgres + Neo4j, fed by SharpHound/AzureHound (README); an attack path is the finding; both attack and defence use it       | identity and privilege domain only; collectors are periodic; no correlation across endpoint telemetry             |
| GUAC (guacsec/guac)                                  | Apache-2.0                         | "aggregates software security metadata into a high fidelity graph database" (SBOM, SLSA, vulnerabilities, scorecards)                          | supply-chain metadata, batch rather than live host telemetry                                                      |
| OpenCTI (OpenCTI-Platform/opencti)                   | Apache-2.0 CE, separate EE licence | STIX 2.1 threat-intelligence knowledge graph, connectors that keep ingesting, observable correlation                                           | threat-intelligence knowledge, not host telemetry; no behavioural baselines                                       |

### Continuous host and endpoint collection (no graph)

- **Velociraptor** (AGPL-3.0): "endpoint visibility and collection tool", host state collected through VQL queries; fleet-oriented triage. The closest open endpoint collector to Cybereason's sensor, without the graph or correlation.
- **osquery** (Apache-2.0 AND GPL-2.0 dual) with **Fleet** (MIT Expat outside `ee/`): SQL-powered host instrumentation and a fleet manager; scheduled queries give periodic evidence, not a relation graph.
- **Wazuh** (GPL-2.0 / AGPL-3.0 mix): open-source SIEM/XDR with agents, a manager rule engine and an OpenSearch-fork indexer; correlation is rule-based. Already reviewed and rejected for this estate on 2026-10-16 (`2026-10-16_01-43_wazuh-review-systemnix-pbx.md`).
- **Elkeid** (ByteDance; Agent/Server/RASP Apache-2.0, Driver GPLv2, Console and HUB under own licences): host and container intrusion detection at scale; the closest open architecture to an endpoint EDR product, with rule plugins rather than a graph.
- **Falco**, **Tracee**, **Tetragon** (all Apache-2.0): eBPF runtime security event streams and rule or policy detection; Tracee adds forensics capture. Evidence collection at the syscall layer, no graph.
- **OpenEDR** (Comodo): source-available under the CASL, not an OSI licence; Windows only.

### Network-side continuous evidence and relation scoring

- **Zeek** (BSD-3-Clause): the canonical continuous network evidence log set. **Suricata** (GPL-2.0): NSM engine with signatures.
- **Arkime** (Apache-2.0): large-scale full packet capture, indexing and session database.
- **RITA** (GPL-3.0): ingests Zeek logs and scores beaconing and long connections — the nearest thing to a relation-deviation rule (a pair that talks on a rhythm no other pair does), but offline scoring, not a live graph.
- **Maltrail** (MIT): malicious traffic detection.
- **Security Onion** and **Malcolm** bundle Zeek, Suricata, Arkime and dashboards into an NSM platform (not re-audited here).

### Evidence to case, and artefact triage

- **Timesketch** (Apache-2.0): collaborative forensic timeline analysis.
- **TheHive** (AGPL-3.0; the repository description notes commercial distribution) with Cortex analyzers: alert to case to task flow — the verdict side of the pattern, without the graph.
- **Chainsaw** (GPL-3.0), **Hayabusa** (RPL-1.5): fast Windows event and artefact triage; **Sigma** is the shared rule corpus.

### The observability cousin already present or evaluated here

- **SigNoz** (MIT outside `ee/` and `cmd/enterprise/`): already this estate's three-pillar stack and service map.
- **Coroot** (Apache-2.0): eBPF, automatic service map, predefined inspections (README). Closest open product to "findings derived from a live relation graph", inside observability; evaluated 2026-04-05 (`coroot-evaluation.md`).
- **DeepFlow** (Apache-2.0): eBPF AutoMetrics and AutoTracing across hosts; evaluated 2026-04-05 (`deepflow-evaluation.md`).
- **Cilium Hubble** (Apache-2.0, inside Cilium): eBPF flow observability and service dependency view for Kubernetes.
- **Pixie** (Apache-2.0): Kubernetes-native eBPF auto-telemetry.
- **Jaeger** (Apache-2.0), **Grafana Tempo** (AGPL-3.0): service graphs derived from traces.
- **Parca** (Apache-2.0): continuous profiling, already trialed here (`2026-12-09_ebpf-continuous-profiling-parca-trial.md`).

### Graph stores, if one insisted on a separate database

**Neo4j Community** (GPL-3.0), **Memgraph** (Business Source License 1.1 and Memgraph Enterprise License), **JanusGraph** (Apache-2.0), **NebulaGraph** (Apache-2.0), **Apache AGE** (Apache-2.0, PostgreSQL extension), **Kuzu** (MIT, archived 2025-10-10). None is needed for this design: go-cqrs-lite's metaengine already spans SQLite, DuckDB, PostgreSQL and graph engines, and the CRM bench found no engine bottleneck.

### What the survey means for this estate

- The gap this report addresses — one shared evidence/finding vocabulary over journals that already exist — is not closed by any of these projects for this estate; it stays our own small build.
- If an external component is ever wanted: Velociraptor or osquery/Fleet for endpoint evidence, Zeek/Arkime for network evidence, Cartography or BloodHound CE as the shape to copy for graph queries, OpenCTI for threat intel, TheHive/Timesketch for the case and timeline side. Adopt one only when a concrete question cannot be answered from the existing collectors.
- Nothing here changes the phase plan; the prioritised build remains the shared vocabulary, CRM, the SystemNix fleet graph, the financial chain, then the rest.

## Sources

- Darknet Diaries Episode 89 page: `https://darknetdiaries.com/episode/89/`; transcript: `https://darknetdiaries.com/transcript/89`; feed item dated Tue, 06 Apr 2021. Locally: `~/.cache/dd-transcripts/89.html`.
- Open-source candidates: GitHub API `/repos/<owner>/<name>` (description, stars, licence object, last push) and each repository's `LICENSE` / `COPYING` / `README.md` fetched 2026-12-28.
- Local evaluations: `2026-10-16_01-43_wazuh-review-systemnix-pbx.md`, `coroot-evaluation.md`, `deepflow-evaluation.md`, `2026-12-09_ebpf-continuous-profiling-parca-trial.md`, `2026-10-14_20-25_crowdsec-nixos-study.md`.
- SystemNix: `lib/integration-manifest.nix`, `modules/nixos/services/integration.nix`, `lib/ports.nix`, `docs/agents/monitoring.md`.
- crm: `docs/agent/ARCHITECTURE.md` (identity-evidence, relations and the graph, graph bench and traversal defect, graph storage verdict).
- CV: `internal/graphvocab/graphvocab.go`, `README.md`.
- paperless-facts: `AGENTS.md`, `internal/` (ledger, extract, roster, goldscore).
- bank-sync: `AGENTS/02-architecture.md` (ProfileFeed, entity registry).
- journal: `docs/DOMAIN_LANGUAGE.md`, `internal/domain/evidence_link.go`, `source_ref.go`.
- monitor365: `docs/architecture/overview.md`, `crates/analytics/src/`.
- pbx-artmann: `docs/DOMAIN_LANGUAGE.md`, `docs/evidence/`.
- go-cqrs-lite: `metadata/v4/README.md`, `graph/v4/README.md`, `system/v4/causal_edges.go`, `system/v4/README.md`.
- cqrs-htmx: `adminui/`.
