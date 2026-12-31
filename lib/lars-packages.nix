# Single source of truth for the LarsArtmann tool packages: the Go tools, and
# `hwid`, a Rust build (github:LarsArtmann/hardware-identity).
#
# Consumers: flake/parts/packages.nix (`nix build .#<name>`) and
# platforms/common/packages/base.nix (`attrValues` → PATH on both hosts).
# Every entry also lands in the `quick-go` pre-deploy batch, which is why a
# stale vendorHash anywhere in this set fails before a deploy pays for a
# toplevel build.
#
# Service modules that need one of these packages directly take it from the
# same flake input, NOT from this file, so a shim here does not reach them.
# Where a module binds the same input the vendorHashes must match (twins are
# named inline; both surfaces move in one pass).
#
# An entry resolves to null when its input exposes no package for this
# system, or when the locked rev predates the attr; lib.filterAttrs at the
# bottom drops those.
{
  lib,
  inputs,
}:
system:
let
  flakePkg = input: (input.packages.${system} or { }).default or null;

  # A named (non-default) package of a flake input; null when the locked rev
  # does not expose it yet, so a consumer edit can land before the re-lock.
  flakePkgNamed = input: attr: (input.packages.${system} or { }).${attr} or null;

  # Consumer-side vendorHash shim: only the attrset form works, `.override`
  # does not exist on upstream-flake packages.
  #
  # SHIM DOCTRINE — full detail in docs/agents/nix-flakes.md:
  #
  # - A shim exists because the hash upstream's own flake bakes does not
  #   reproduce under OUR followed nixpkgs graph, or because upstream is
  #   stale at the locked rev. Both are visible as `specified … got …` on the
  #   package's go-modules FOD.
  # - Two re-stale drivers, and they are not interchangeable: an input that
  #   FOLLOWS our nixpkgs re-stales when the root pin moves, a non-follower
  #   re-stales when its own lock moves. Expect the whole consumer family to
  #   re-probe after any root pin move; "a root float broke it" is only a
  #   valid diagnosis for the follower class.
  # - Every hash passed here is a first-hand probe AT THE LOCKED REV. The
  #   per-wave spec/got trail belongs in git history and the deploy logs, not
  #   in this file.
  # - DROP a shim when the failing FOD's `got` equals the upstream bake at
  #   the locked rev; that equality is the whole drop-safety test. A stale
  #   shim is a drift treadmill: it re-stales at the next lock move even
  #   when upstream was already correct.
  # - Never add or re-pin one by hand. Re-add only with fresh nix-hash-fix
  #   evidence, and never leave the same package shimmed on two surfaces with
  #   different values: that builds two go-modules derivations per deploy.
  # - A valid FOD output path proves nothing. A fixed-output path is keyed by
  #   the SPECIFIED hash, so a stale shim silently reuses an older module
  #   tree and only the compile step fails; verify with
  #   `nix-store --realise --check <pkg>-go-modules.drv`.
  flakePkgShim =
    input: attr: hash:
    let
      pkg = (input.packages.${system} or { }).${attr} or null;
    in
    if pkg == null then null else pkg.overrideAttrs { vendorHash = hash; };
in
lib.filterAttrs (_: v: v != null) {
  # A fork, and it pins its own templ generation upstream (build-tagged
  # tools.go running `go run …/cmd/templ`), which is why the floating nixpkgs
  # templ CLI can no longer emit code the runtime rejects. The source-rename
  # shim that used to live here existed only because bare `templ generate`
  # claimed a hand-written *_templ.go name — do not bring it back.
  art-dupl = flakePkg inputs.art-dupl;
  branching-flow =
    flakePkgShim inputs.branching-flow "default"
      "sha256-1IOhOiaKVPA4Wy4x6ZX4W3sIy7Stdf+ktvGKx1NXSeg=";
  # Input is called brandid-lint, not go-branded-id — that name is taken by an
  # older non-flake source pin in flake.nix. CV's change gate takes the binary
  # from PATH.
  brandid-lint = flakePkg inputs.brandid-lint;
  # Sole consumer is modules/nixos/services/overview.nix, so the shim creates
  # no second buildflow derivation. Upstream's vendorHash.nix is still stale at
  # the locked rev; re-probed at 3b7311a on the 2026-12-12 wave (buildflow
  # moved off 9838f36, so the earlier HIn7KAVP value was void).
  # RE-STALE 2026-12-13 (buildflow@dec6d15): the 04:21 deploy battery
  # enumerated spec 0G2tGpPs, got Kw8ulNYG; applied from
  # /var/log/systemnix-deploys/2026-12-13_04-21-06.log with scripts/fod-hash-diff.sh.
  buildflow =
    flakePkgShim inputs.buildflow "default"
      "sha256-ShiEST6hGyjy+vayE3De5sHb8mvBHjNF0jxa0aok2so=";
  # The birthday-driven networking CLI (`bn`), and `bn web`, which
  # modules/nixos/services/business-networking.nix serves on loopback behind
  # the protected bn.<domain> vHost (runbook docs/services/business-networking.md).
  business-networking = flakePkg inputs.business-networking;
  # git-history → CV-facts CLI (scan/mesh), plus the cvagent.nix timer.
  cvagent = flakePkg inputs.cvagent;
  # NOT flakePkg: go-cqrs-lite's packages.default is a deliberate no-op
  # derivation (BuildFlow's `nix build .` needs it), so resolving `default`
  # here would silently remove the binary. The real CLI is packages.cqrs-lint.
  cqrs-lint =
    flakePkgShim inputs.go-cqrs-lite "cqrs-lint"
      "sha256-b7Ye635bEa4C9m3GZhpeLRX5Byuiaw4Q4jUhhDj6E8o=";
  # Sibling CLIs under go-cqrs-lite cmd/<name>/v4, packaged upstream by
  # `mkCli`. They stay null until the go-cqrs-lite lock moves past that
  # flake.nix change.
  cqrs-gen = flakePkgNamed inputs.go-cqrs-lite "cqrs-gen";
  cqrs-upgrade =
    flakePkgShim inputs.go-cqrs-lite "cqrs-upgrade"
      "sha256-XKzOYfmjGLOMO+BD3IKASMhK2nqnX/j+NdYhZorz9E0=";
  # NOT SHIPPED 2026-12-12: upstream's package of cqrs-bench does not build at
  # 6115f036. Its go.mod takes Result.CPUShare, SysShare and PeakRSSBytes from
  # the unreleased benchkit tree through a sibling replace ("stripped by
  # tag-release.sh at cut time", says the comment there), and the Nix build
  # vendors the released benchkit v4.7.0, which has no such fields
  # (`undefined` at render_sweep.go:184 and :188). A vendorHash shim cannot
  # reach that: the go-modules FOD builds, the compile step fails. It blocked
  # every evo-x2 toplevel build from the lock move of 2026-12-11 on. Restore
  # the `flakePkgNamed inputs.go-cqrs-lite "cqrs-bench"` line when the lock
  # carries a benchkit tag that has the three fields.
  cqrs-bench = null;
  # The docs-health battery gates (freshness / annotate / routing / cadence /
  # strike) as one stdlib-only multi-call binary, plus the legacy-name
  # wrappers. vendorHash is null by that contract, so this entry has no FOD
  # and can never need a shim.
  docs-gates = flakePkg inputs.docs-gates;
  # Follower class: erraudit's own lock tracks nixos-unstable, so when that
  # lock moves past our root nixpkgs pin the upstream bake stales again and
  # this shim re-fires. Watch row lives in lib/lock-audit.nix.
  erraudit =
    flakePkgShim inputs.erraudit "default"
      "sha256-Vw01tv4dUoV7D5sT9DMxTY+/VXdNQISytUmNzhH3igs=";
  go-auto-upgrade =
    flakePkgShim inputs.go-auto-upgrade "default"
      "sha256-01j8b6TsdzYyEWmvimzmzlCjudEW0YbrhmmHR0G08Jw=";
  # vendorHash stale again on the 2026-12-06/07 lock wave (upstream floated);
  # shim re-added with the got hash from the first-hand keep-going enumeration
  # (docs/todo/pipeline.md lock-wave row; got in ~/.cache/lc-deploy/build.log).
  go-humanize-linter =
    flakePkgShim inputs.go-humanize-linter "default"
      "sha256-drfRSF6vDz4PVD6Mo4xL5W4viKLvBC3MRH+cwAknSKk=";
  # Churn × complexity hotspot CLI, the code-risk evidence source for
  # Overview's /risk matrix. Non-follower input. The fix is committed but
  # unpushed in ~/projects/go-hotspot (d647f65); drop the shim once it reaches
  # the remote and the input floats past it.
  go-hotspot =
    flakePkgShim inputs.go-hotspot "default"
      "sha256-gxpziPVF/3gbHvTMhul/6X1zsr3Q04yH455WuUbOv/U=";
  # Re-probed at bdf521e4 (2026-12-12): the source rev moved 46a233ed →
  # bdf521e4 and the got did NOT, because the module set did not.
  go-structure-linter =
    flakePkgShim inputs.go-structure-linter "default"
      "sha256-56VyKr5J1CllvKQjUJsO8MKZc5+CYhGlwBL4aclmBmo=";
  golangci-lint-auto-configure =
    flakePkgShim inputs.golangci-lint-auto-configure "default"
      "sha256-hTdhtAMOOyem5wbs4ZrRU/p2UiT7okL/2wzOCiCRsK8=";
  # The `hwid` CLI (this machine's composite hardware fingerprint, the
  # hardware-identity input): the one Rust tool in this set, on the PATH of
  # every host that reads it. Taken by name: the input's `default` package is
  # its devShell. rpi3-dns, kaby and broadwell do not read this set and list
  # the same package in systems/ (tests/test-hardware-identity-config.nix
  # reads it back from every host). No FOD hash to shim: cargoLock vendors
  # without one.
  hwid = flakePkgNamed inputs.hardware-identity "hwid";
  # Billing CLI + dashboard backend, served by
  # modules/nixos/services/invoices-dashboard.nix on loopback :8110 behind the
  # protected invoices.home.lan vHost (runbook docs/services/invoices-dashboard.md).
  invoices = flakePkg inputs.invoices;
  # Graph CLIs: dotgen (the default), linklint, commandlint. The same input
  # feeds the static site at knowledge.<domain>
  # (modules/nixos/services/knowledge-graph.nix). Non-follower input: its
  # vendorHash is validated against its own locked nixpkgs, not ours.
  knowledge-graph = flakePkg inputs.knowledge-graph;
  # I/O surface manifest gate (init/check/render/lint), the fleet I/O-BOM
  # gate. Non-follower input.
  io-surface =
    flakePkgShim inputs.io-surface "default"
      "sha256-cX2gdIsLCgBadN5+QGjBu731RWIP0D6qfTuibXpaK1E=";
  # Accounting kernel CLI (chart, double-entry journal, reconciliation, VAT)
  # plus `journal serve`, which refuses non-loopback binds: loopback :8484
  # behind journal.home.lan. Private repo (git+ssh input + CI deploy key).
  # TWIN SURFACE: modules/nixos/services/_journal-package.nix carries the same
  # vendorHash for both module defaults — the two lines move together.
  journal =
    flakePkgShim inputs.journal "default"
      "sha256-Fi7mnIj2o+xogbAhpStpemWbHWucJebYyD8XONlX9TQ=";
  library-policy =
    flakePkgShim inputs.library-policy "default"
      "sha256-t0QEFq2HEwC0v/U2OtiJD2Hi+zYLVR/SQEXJqeJmVGo=";
  # The sales-lead engine CLI (ingest, enrich, review, sync, serve;
  # github:LarsArtmann/lead-engine), the binary lead-engine.service also runs.
  lead-engine = flakePkg inputs.lead-engine;
  md-go-validator =
    flakePkgShim inputs.md-go-validator "default"
      "sha256-CG9ImrlPsFZJ0cU4u7vJ5ud7xYdRsQfv8KKxx8TEa2Q=";
  # depgraph CLI: renders the Go monorepo dependency graph and answers
  # who-uses / why / update-plan / release-suggestions. Private repo (git+ssh
  # input + CI deploy key).
  project-dependency-graph =
    flakePkgShim inputs.project-dependency-graph "default"
      "sha256-KkyCFyHhppo5+W2FdvUVT6hMsVQJ+FSqVOYiRTGTrdU=";
  # Keeps ~/.mrconfig in sync with GitHub repos; the PATH binary and
  # modules/nixos/services/mr-sync.nix ride the same input.
  mr-sync = flakePkg inputs.mr-sync;
  project-meta =
    flakePkgShim inputs.project-meta "default"
      "sha256-JmAfTrxCIpp3gtCeeq9HQI0D+MWiMYDgle/3o803vwI=";
  # Daemon + admin packages, both consumed by
  # modules/nixos/services/project-discovery-daemon.nix. Non-follower input:
  # its own lock governs the FOD content.
  project-discovery-daemon = flakePkg inputs.project-discovery-daemon;
  # Daemon; the module twin modules/nixos/services/projects-management-automation.nix
  # consumes this flake's own package attr — both surfaces carry the SAME
  # vendorHash shim (2026-12-06/07 lock wave; got from the first-hand
  # keep-going enumeration, ~/.cache/lc-deploy/build.log).
  projects-management-automation =
    flakePkgShim inputs.projects-management-automation "default"
      "sha256-pEBnTTvFwK+e7949kyzvL8bn6WZ0K/fyzjV3QfkKT7s=";
  samber-linter =
    flakePkgShim inputs.samber-linter "default"
      "sha256-CTZrTFlLxMO1vjHPmuiMGwKCS+AOMqoc9eqfqSvPDp8=";
  # The flake input (floats on main) replaces pkgs.templ, which still ships a
  # 0.3.1020-era generator whose output no longer compiles against trees
  # regenerated for templ >= v0.3.1100 (upstream ADR-0004 removed
  # templ.ResolveAttributeValue). Application consumers keep their OWN templ
  # inputs pinned to their go.mod runtime, so this binary never leaks into
  # their builds.
  templ = flakePkg inputs.templ;
  # Timesheet CLI, and `timesheet serve` via
  # modules/nixos/services/timesheets.nix on loopback :8109 behind
  # timesheets.home.lan (runbook docs/services/timesheets.md).
  # doCheck = false: upstream's event-replay suite fails in this sandbox, and
  # a rev pinned here earlier was eval-dead (upstream had deleted go.sum).
  # Re-enable when the suite is sandbox-safe. TWIN SURFACE: the service
  # module's `package` default carries the same overrideAttrs.
  timesheets = inputs.timesheets.packages.${system}.default.overrideAttrs {
    doCheck = false;
  };
  # null, not a package: the root-nixpkgs bump moved the followed bun to
  # 1.4.2, which re-hashes the deps FOD (inline in its flake, so not
  # overridable here) and breaks --frozen-lockfile on every lockfile
  # regenerated after 448b941. The input is pinned to 448b941 meanwhile.
  # Restore when upstream regenerates bun.lock under nixpkgs' current bun,
  # re-pins depsHash, and the input re-locks past it.
  todo-list-ai = null;
  # The outbound touchpoint daemon (`touchbase`), which
  # modules/nixos/services/touchbase.nix also takes from this input (one
  # package on both surfaces, so there is no twin vendorHash). Its upload
  # step execs pingen-spike, which stays with the module: it is a credential
  # tool of that unit, not a tool for a shell.
  touchbase = flakePkg inputs.touchbase;
  # Upstream's checkPhase shells out to git (TestDoctorTreeGofmt runs
  # `git init -q`), which the go sandbox does not ship, hence git in
  # nativeBuildInputs. doCheck = false: upstream's own TestAgentsDocSizeGuard
  # is red at the locked rev (their AGENTS.md exceeds their own budget), so
  # drop the gate once upstream prunes it.
  # TWIN SURFACE: modules/nixos/services/tq-agent-pool.nix carries the same
  # vendorHash.
  tq = (flakePkg inputs.go-taskqueue).overrideAttrs (old: {
    nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [
      inputs.nixpkgs.legacyPackages.${system}.git
    ];
    doCheck = false;
    vendorHash = "sha256-TbqKOJ57ZVdEZpyrHY96keDmGFzSZDC3+uEaPriouo8=";
  });
}
