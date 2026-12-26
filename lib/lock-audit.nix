# flake.lock infra-follows audit (2026-10-02 lock dedup).
#
# Nix locks one node per input-graph PATH: any root input that declares an
# infra dep (flake-parts, treefmt-nix, nixpkgs, systems, flake-utils,
# flake-compat, git-hooks) without a `follows` pin to the root carries its
# own duplicate lock copy. Before the 2026-10-02 dedup that accumulated 421
# lock nodes for 235 unique revs; a blanket lock wave regrows it silently.
# flake-compat + git-hooks joined the guarded set 2026-10-08 (root-promoted
# at the consumers' shared revs — see the input blocks above the
# infra-follows group in flake.nix). Alias detection was tightened to
# node-key IMAGE semantics 2026-10-14 (see the isAlias comment below).
#
# This audit runs at EVAL time (forced via builtins.seq in flake.nix outputs)
# and fails any eval when a NEW root-owned, unfollowed infra edge appears.
# Deep edges (a tool's copy of another tool locking infra) are ignored for
# all deps EXCEPT treefmt-nix: since 2026-10-14 every declared treefmt-nix
# edge anywhere in the graph must resolve to the root pin — Nix input
# overrides chain to any depth, so a deep treefmt copy IS fixable from
# SystemNix (the discordsync.inputs.art-dupl.inputs.treefmt-nix.follows
# class, see the infra-follows group in flake.nix) and is therefore
# guarded here. The other deep infra classes remain upstream-queued.
#
# Semantics: for each root input X and infra dep D, the entry
# nodes.X.inputs.D must be either
#   - absent,
#   - a follows alias (a string naming a root input), or
#   - a path array (["<root-input>" ...]),
# and NEVER a plain node-key string of its own. Anything else is a violation
# unless listed in `deliberate` below with a reason.
#
# fix for a violation: add `<input>.inputs.<dep>.follows = "<dep>";` to the
# infra-follows group at the end of the inputs attrset in flake.nix
# (eval-only deps are ALWAYS safe to follow). Only if the consumer's FODs
# were validated against its own pin (qmd bun, discordsync rollback class)
# add a documented entry to `deliberate` instead — never both.
# `lock` is the parsed flake.lock; `deliberate` (optional, attrset
# "<input>.<dep>" -> reason) overrides the built-in non-follow table — used
# by the self-test fixtures, which contain none of the real edges.
#
# Identity-duplicate guard (2026-12-17 lock dedup): Nix writes one lock node
# per input-graph PATH, so one source at one rev that several inputs resolve
# to is stored ONCE (same narHash, same store path) but listed several times.
# The identity-follows group in flake.nix collapses every such twin that no
# upstream decision holds apart. A twin is HELD — and excused here — when its
# owning edge (every node has at most one plain edge into it) is one of:
#   - a root input (two root names over one source: a raw view and a flake
#     view, e.g. go-branded-id and brandid-lint) — a root input is never
#     re-pointed;
#   - an upstream pin: the consumer's own flake.nix declares the input at a
#     rev or a tag, which the lock's `original` carries (`rev`, or a `ref`
#     that is not a branch). A follow would silently hold that consumer at
#     the twin's rev after its next pin bump — never follow a pin;
#   - a `deliberate` entry.
# Anything else is a violation whose fix line is printed verbatim. Canonical
# (the member the others follow): a root input, then a pinned member, then a
# member with inputs, then the shortest input path.
{
  lock,
  deliberate ? {
    "discordsync.nixpkgs" =
      "FOD cache-hit interim rollback (2026-09-23): upstream vendorHash validated against its own locked nixpkgs";
    "project-dependency-graph.nixpkgs" =
      "vendorHash validated against upstream's own locked nixpkgs (go 1.27.1 via nixos-unstable; following would re-tool the go-modules FOD on every root-nixpkgs bump — the 2026-10-05 a7868a7 wave class)";
    "qmd.nixpkgs" = "bun nodeModules FOD hash validated against upstream's own nixpkgs bun";
    "templ.nixpkgs" =
      "templ's go-modules FOD is validated against its own nixpkgs pin (root-promoted 2026-10-14 for the inboxclean/overview subtree collapse)";
    "crm.nixpkgs" =
      "same rev as root nixpkgs today (7fd4004); follow flip pending the crm follows [decision] (docs/todo/upstream.md wave5 note)";
    "journal.nixpkgs" =
      "vendorHash validated against upstream's own locked nixpkgs (go 1.27.2 toolchain; first-hand probe 2026-10-19 at ba60fe0d); following would re-tool the go-modules FOD on every root-nixpkgs bump — the pdg wave class";
    "cvagent.nixpkgs" =
      "vendorHash validated against upstream's own locked nixpkgs (go_1_27 toolchain; first-hand probe 2026-11-01 at ee31793 built clean through its own pins); following would re-tool the go-modules FOD on every root-nixpkgs bump — the journal wave class";
    "timesheets.nixpkgs" =
      "vendorHash must stay validated against upstream's own locked nixpkgs (go 1.27.2 tarball pin; following would re-tool the go-modules FOD on every root-nixpkgs bump — the journal wave class). Probe history: green with tests 2026-11-10 at 0304e2a; that rev was eval-dead by 2026-11-12 (branch tip with doCheck = false); the upstream bake no longer reproduced (first-hand 2026-11-28), so the consumer-side vendorHash shim state lives in the timesheets block of lib/lars-packages.nix, the single source of truth";
    "invoices.nixpkgs" =
      "vendorHash validated against upstream's own locked nixpkgs (baked upstream; first-hand probe 2026-11-10 at f72f78e via detached worktree); following would re-tool the go-modules FOD on every root-nixpkgs bump — the journal wave class";
    "io-surface.nixpkgs" =
      "vendorHash validated against upstream's own locked nixpkgs (go_1_27 via go-standard; first-hand probe 2026-11-11 built green through its own pins); following would re-tool the go-modules FOD on every root-nixpkgs bump — the journal wave class";
    "summit-planner.nixpkgs" =
      "vendorHash validated against upstream's own locked nixpkgs (baked upstream; first-hand probe 2026-11-21 at 8573311 built green from the remote ref); following would re-tool the go-modules FOD on every root-nixpkgs bump — the journal wave class";
    "go-hotspot.nixpkgs" =
      "vendorHash validated against upstream's own locked nixpkgs (refreshed upstream 2026-11-26 after the baked value went stale; first-hand `nix build .` green through its own pins); following would re-tool the go-modules FOD on every root-nixpkgs bump — the journal wave class";
    "reports-system.nixpkgs" =
      "vendorHash validated against upstream's own locked nixpkgs (baked upstream; the 04:33 reports-system integration report specifies the no-follow; first-hand eval probe at input declaration 2026-11-28); following would re-tool the go-modules FOD on every root-nixpkgs bump — the journal wave class";
    "knowledge-graph.nixpkgs" =
      "vendorHash validated against upstream's own locked nixpkgs (go_1_27 toolchain, baked upstream; first-hand eval probe at input declaration 2026-12-03); following would re-tool the go-modules FOD on every root-nixpkgs bump — the invoices wave class";
    "storbi.nixpkgs" =
      "vendorHash validated against upstream's own locked nixpkgs (baked upstream via go-standard deps FOD; first-hand probe 2026-12-15 built green through its own pins); following would re-tool the go-modules FOD on every root-nixpkgs bump — the journal wave class";
    "lead-engine.nixpkgs" =
      "vendorHash validated against upstream's own locked nixpkgs (baked upstream, go-standard with go_1_27; first-hand probe 2026-12-26 at 900dc9a7 built the package green under its own lock); following would re-tool the go-modules FOD on every root-nixpkgs bump (the journal wave class)";
    "hermes-agent.home-manager" =
      "hermes-agent's graph is held as one set with the rev-pinned nixpkgs-hermes (the gen-992/997-proven graph); its home-manager is identity-equal to the root's today, and a follow would pair it with whatever nixpkgs the root floats to";
    "hermes-agent.pyproject-build-systems" =
      "hermes-agent's graph is held as one set with the rev-pinned nixpkgs-hermes (see hermes-agent.home-manager)";
    "hermes-agent.pyproject-nix" =
      "hermes-agent's graph is held as one set with the rev-pinned nixpkgs-hermes (see hermes-agent.home-manager)";
  },
}:
let
  inherit (lock) nodes;
  rootInputs = nodes.root.inputs;

  infraDeps = [
    "flake-parts"
    "treefmt-nix"
    "nixpkgs"
    "systems"
    "flake-utils"
    "flake-compat"
    "git-hooks"
  ];

  # A string dep value is a follows alias iff it names the node key a ROOT
  # input actually resolves to (the IMAGE of rootInputs), never merely a
  # root input NAME: node keys are allocation-order artifacts and CAN
  # collide with input names (2026-10-14 blind spot — art-dupl's edge value
  # "flake-parts" named the root INPUT while pointing at its own separate
  # "flake-parts" node; root's real node was "flake-parts_4"). Canonical
  # locks encode flake.nix follows as arrays; a plain string pointing at
  # root's own node (shared-node form, see the clean fixture) is an alias.
  rootNodeKeys = builtins.filter builtins.isString (builtins.attrValues rootInputs);
  isAlias = value: builtins.isString value && builtins.elem value rootNodeKeys;

  # Resolve a follow path (list of input names, root-relative) to a node
  # key; restarts at the root whenever a segment hits a nested follow
  # array (canonical locks compose chained follows that way).
  resolveFollow =
    seg0:
    let
      go =
        segs: cur:
        if segs == [ ] then
          cur
        else
          let
            v = (nodes.${cur}.inputs or { }).${builtins.head segs} or null;
          in
          if v == null then
            null
          else if builtins.isString v then
            go (builtins.tail segs) v
          else
            go (v ++ builtins.tail segs) (lock.root or "root");
    in
    go seg0 (lock.root or "root");

  rootTreefmtKey =
    let
      v = rootInputs.treefmt-nix or null;
    in
    if v == null then
      null
    else if builtins.isString v then
      v
    else
      resolveFollow v;

  shortestInputPaths =
    let
      rootNode = lock.root or "root";
      discover =
        paths: current:
        builtins.filter (edge: edge != null) (
          builtins.map (
            name:
            let
              value = (nodes.${current}.inputs or { }).${name} or null;
            in
            if builtins.isString value && !builtins.hasAttr value paths then { inherit name value; } else null
          ) (builtins.attrNames (nodes.${current}.inputs or { }))
        );
      go =
        frontier: paths:
        if frontier == [ ] then
          paths
        else
          let
            step =
              builtins.foldl'
                (
                  acc: node:
                  let
                    found = discover acc.paths node;
                  in
                  {
                    paths =
                      acc.paths
                      // builtins.listToAttrs (
                        builtins.map (edge: {
                          name = edge.value;
                          value = acc.paths.${node} ++ [ edge.name ];
                        }) found
                      );
                    frontier = acc.frontier ++ builtins.map (edge: edge.value) found;
                  }
                )
                {
                  frontier = [ ];
                  inherit paths;
                }
                frontier;
          in
          go step.frontier step.paths;
    in
    go [ rootNode ] { ${rootNode} = [ ]; };

  inputPathsTo =
    nodeKey:
    let
      paths = shortestInputPaths;
    in
    builtins.filter (names: names != [ ]) (
      builtins.concatMap (
        from:
        let
          fromPath = paths.${from} or null;
        in
        if fromPath == null then
          [ ]
        else
          builtins.concatMap (
            name:
            let
              value = (nodes.${from}.inputs or { }).${name} or null;
            in
            if builtins.isString value && value == nodeKey then [ (fromPath ++ [ name ]) ] else [ ]
          ) (builtins.attrNames (nodes.${from}.inputs or { }))
      ) (builtins.attrNames nodes)
    );

  showInputPath = names: builtins.concatStringsSep "/" names;

  treefmtFollowsOverride =
    names:
    "${builtins.concatStringsSep ".inputs." names}.inputs.treefmt-nix.follows = \"treefmt-nix\";";

  inputPathLabel =
    nodeName:
    let
      consumers = inputPathsTo nodeName;
    in
    if consumers == [ ] then
      ""
    else
      " at input path${
         if builtins.length consumers == 1 then "" else "s"
       } ${builtins.concatStringsSep ", " (builtins.map showInputPath consumers)}";

  # Deep treefmt-nix guard (2026-10-14): every declared treefmt-nix edge
  # in the whole graph — not just root-owned ones — must resolve to the
  # root pin. Catches both a re-grown deep copy (the discordsync →
  # art-dupl_3 → treefmt-nix_2 class) and a root override that went inert
  # (upstream dropped the input the override pointed through — the
  # latent-drift class in docs/agents/nix-flakes.md).
  deepTreefmtViolations = builtins.concatMap (
    nodeName:
    let
      value = (nodes.${nodeName}.inputs or { }).treefmt-nix or null;
      resolved =
        if builtins.isString value then
          value
        else if builtins.isList value then
          resolveFollow value
        else
          null;
    in
    if value == null || rootTreefmtKey == null || resolved == rootTreefmtKey then
      [ ]
    else if builtins.isString value then
      [
        "${nodeName}${inputPathLabel nodeName} locks its own treefmt-nix deep copy (node ${value}, rev ${
          (nodes.${value}.locked or { }).rev or "?"
        }) — ${
          let
            consumers = inputPathsTo nodeName;
          in
          if consumers == [ ] then
            "no root input path reaches this node (orphan) — regenerate the lock"
          else
            "add ${
              builtins.concatStringsSep ", " (
                builtins.map (line: "'${line}'") (builtins.map treefmtFollowsOverride consumers)
              )
            } to the infra-follows group in flake.nix, then regenerate the lock (a plain `nix flake lock` in a throwaway worktree — docs/agents/nix-flakes.md, Infra follows & lock hygiene)"
        }"
      ]
    else
      [
        "${nodeName}${inputPathLabel nodeName} treefmt-nix follow resolves to node ${
          if resolved == null then "<dangling-path>" else resolved
        }, not the root treefmt-nix pin (${rootTreefmtKey}) — a root override went inert or points elsewhere"
      ]
  ) (builtins.attrNames nodes);

  edgeViolations =
    let
      checkInput =
        inputName: nodeKey:
        let
          nodeInputs = nodes.${nodeKey}.inputs or { };
        in
        builtins.concatMap (
          dep:
          let
            value = nodeInputs.${dep} or null;
            isDeliberate = builtins.hasAttr "${inputName}.${dep}" deliberate;
            bad = value != null && !isAlias value && !builtins.isList value && !isDeliberate;
          in
          if bad then
            [
              "${inputName} locks its own '${dep}' (node ${value}, rev ${
                (nodes.${value}.locked or { }).rev or "?"
              }) — add '${inputName}.inputs.${dep}.follows = \"${dep}\";' to the infra-follows group in flake.nix"
            ]
          else
            [ ]
        ) infraDeps;
    in
    builtins.concatMap (
      inputName:
      let
        ref = rootInputs.${inputName};
      in
      if builtins.isString ref && builtins.hasAttr ref nodes then checkInput inputName ref else [ ]
    ) (builtins.attrNames rootInputs);

  # A deliberate entry pointing at an edge that no longer exists is stale
  # configuration — fail so the table cannot rot.
  staleDeliberate =
    let
      activeEdges = builtins.concatLists (
        builtins.map (
          inputName:
          let
            ref = rootInputs.${inputName};
          in
          if builtins.isString ref && builtins.hasAttr ref nodes then
            builtins.map (dep: "${inputName}.${dep}") (builtins.attrNames (nodes.${ref}.inputs or { }))
          else
            [ ]
        ) (builtins.attrNames rootInputs)
      );
    in
    builtins.map (key: "deliberate allowlist entry '${key}' matches no live edge — remove it") (
      builtins.filter (key: !builtins.elem key activeEdges) (builtins.attrNames deliberate)
    );

  ### Identity-duplicate guard (see the header)
  # A `ref` that names a branch (default-deny: anything else is a tag).
  branchRefs = [
    ""
    "master"
    "main"
    "nixos-unstable"
    "fork"
  ];
  isBranchRef = ref: builtins.match "refs/heads/.*" ref != null || builtins.elem ref branchRefs;
  isPinnedNode =
    nodeKey:
    let
      original = nodes.${nodeKey}.original or { };
    in
    builtins.hasAttr "rev" original || (builtins.hasAttr "ref" original && !(isBranchRef original.ref));

  identityKey = nodeKey: builtins.toJSON nodes.${nodeKey}.locked;
  identityClasses = builtins.groupBy identityKey (
    builtins.filter (nodeKey: nodes.${nodeKey} ? locked) (builtins.attrNames nodes)
  );

  # Rank of a class member as the canonical the others follow (compared as a
  # list: owning path first, root input, pinned, has inputs, shortest path).
  nodeRank =
    nodeKey:
    let
      path = shortestInputPaths.${nodeKey} or [ ];
    in
    [
      (if path == [ ] then 1 else 0)
      (if builtins.elem nodeKey rootNodeKeys then 0 else 1)
      (if isPinnedNode nodeKey then 0 else 1)
      (if nodes.${nodeKey} ? inputs then 0 else 1)
      (builtins.length path)
    ]
    ++ path;
  classCanonical =
    members:
    builtins.foldl' (
      best: nodeKey: if nodeRank nodeKey < nodeRank best then nodeKey else best
    ) (builtins.head members) members;

  identityExcuse =
    nodeKey:
    if builtins.elem nodeKey rootNodeKeys then
      "root input"
    else if isPinnedNode nodeKey then
      "upstream pin"
    else
      let
        owners = inputPathsTo nodeKey;
      in
      if owners == [ ] then
        null
      else
        let
          path = builtins.head owners;
        in
        if
          builtins.length path == 2
          && builtins.hasAttr "${builtins.head path}.${builtins.elemAt path 1}" deliberate
        then
          "deliberate"
        else
          null;

  followsLine =
    path: target:
    let
      count = builtins.length path;
    in
    "${
      builtins.concatStringsSep ".inputs." (builtins.genList (i: builtins.elemAt path i) (count - 1))
    }.inputs.${builtins.elemAt path (count - 1)}.follows = \"${target}\";";

  identityRev =
    nodeKey:
    let
      locked = nodes.${nodeKey}.locked or { };
    in
    locked.rev or (locked.narHash or "?");

  identityViolations = builtins.concatMap (
    key:
    let
      members = identityClasses.${key};
    in
    if builtins.length members < 2 then
      [ ]
    else
      let
        canon = classCanonical members;
        target = showInputPath (shortestInputPaths.${canon} or [ ]);
      in
      builtins.concatMap (
        nodeKey:
        if nodeKey == canon || identityExcuse nodeKey != null then
          [ ]
        else if
          (inputPathsTo nodeKey) != [ ] && builtins.length (builtins.head (inputPathsTo nodeKey)) > 1
        then
          [
            "input path ${showInputPath (builtins.head (inputPathsTo nodeKey))} (node ${nodeKey}, rev ${identityRev nodeKey}) is a second lock node for the content already locked at ${target} (same store path) — add '${followsLine (builtins.head (inputPathsTo nodeKey)) target}' to the identity-follows group at the end of the inputs attrset in flake.nix and regenerate the lock"
          ]
        else if (inputPathsTo nodeKey) != [ ] then
          [
            "root input '${builtins.head (builtins.head (inputPathsTo nodeKey))}' (node ${nodeKey}, rev ${identityRev nodeKey}) locks the same content as '${target}' — two root names over one source are a deliberate pair (a raw view and a flake view) or one of them is redundant; a root input is never re-pointed"
          ]
        else
          [
            "node ${nodeKey} (rev ${identityRev nodeKey}) is a second lock node for the content already locked at ${target} (same store path) and no plain input edge owns it — regenerate the lock (a plain `nix flake lock` in a throwaway worktree)"
          ]
      ) members
  ) (builtins.attrNames identityClasses);
in
edgeViolations ++ deepTreefmtViolations ++ staleDeliberate ++ identityViolations
