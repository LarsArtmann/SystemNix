# Scripts and static files of the Hydra layer (modules/nixos/services/
# hydra.nix): the job expression Hydra evaluates, the evaluator's git
# configuration, the host-generated secrets, the two Forgejo tokens, the
# provisioner and the metrics collector. A pure function of its arguments;
# the module owns every path, port and option.
{
  lib,
  pkgs,
  # "github-owner forgejo-owner" pairs: the flake owners whose git-type
  # flake inputs (git+ssh://git@github.com/<owner>/...) resolve to their
  # Forgejo mirrors. Identical names are an org mirrored under its own name.
  forgejoRewrites,
  forgejoPublicUrl,
  forgejoScheme,
  forgejoLocalUrl,
  forgejoPackage,
  forgejoStateDir,
  forgejoUser,
  secretsDir,
  evaluatorDir,
  gitCredentialsFile,
}:
let
  forgejoHost = lib.removePrefix "${forgejoScheme}://" forgejoPublicUrl;
  # git insteadOf rules are prefix rewrites, so every mirrored owner gets
  # its own [url] block (a blanket github.com rule would also swallow public
  # third-party inputs that have no mirror).
  rewriteLines = lib.concatMapStringsSep "\n" (
    pair:
    let
      inherit (builtins) head tail;
      parts = builtins.split " " pair;
      githubOwner = head parts;
      forgejoOwner = head (tail (tail parts));
    in
    ''
      [url "${forgejoPublicUrl}/${forgejoOwner}/"]
        insteadOf = ssh://git@github.com/${githubOwner}/
        insteadOf = https://github.com/${githubOwner}/
        insteadOf = git@github.com:${githubOwner}/
    ''
  ) forgejoRewrites;
in
rec {
  inherit forgejoHost;

  # What nix-eval-jobs evaluates for every jobset: the flake behind the
  # `src` git input, read from the store path nix-prefetch-git made of it
  # (no `.git`, hence the context-free string and a path flake). `kind`,
  # `only` and `system` arrive as Hydra string inputs.
  jobsFile = pkgs.writeText "hydra-jobs.nix" ''
    {
      src,
      system ? "x86_64-linux",
      kind ? "auto",
      only ? "",
      ...
    }:
    let
      b = builtins;
      flake = b.getFlake (b.unsafeDiscardStringContext src.outPath);
      outputs = flake.outputs;
      missing =
        what: b.throw "hydra-jobs: the flake provides no ''${what}";
      # `a or b` is only a select's fallback (`outputs.checks or x`), never a
      # standalone operator: the choice between two outputs is a function.
      pick =
        name: fallback:
        if outputs ? ''${name} then
          (
            let
              jobs = outputs.''${name};
            in
            if jobs ? ''${system} then jobs.''${system} else missing "''${name} for ''${system}"
          )
        else
          fallback;
      set =
        if kind == "hosts" then
          b.mapAttrs (_: host: host.config.system.build.toplevel) (
            outputs.nixosConfigurations or (missing "nixosConfigurations")
          )
        else if kind == "hostEvaluations" then
          let
            hosts =
              (outputs.nixosConfigurations or { })
              // (outputs.darwinConfigurations or { });
            # One tiny derivation per host that names the derivation of the
            # host's system: evaluating the name instantiates that
            # derivation, and the instantiation is the whole proof. The
            # name is passed without its context on purpose. A string that
            # carries a derivation's context makes everything that
            # derivation produces an input of the job, and the queue runner
            # builds missing inputs first: the host's whole system would be
            # built (the VM test's `toy-system` was, 2026-12-18). The build
            # writes the path down. The JOB is named `<host>-evaluates`
            # (that name is the commit status Hydra posts); the attribute
            # of the flake is only the host's name.
            instantiates =
              name: host:
              b.derivation {
                name = "''${name}-evaluates";
                system = system;
                builder = "/bin/sh";
                args = [ "-c" "printf '%s' \"$systemDrv\" > $out" ];
                systemDrv = b.unsafeDiscardStringContext host.config.system.build.toplevel.drvPath;
                preferLocalBuild = true;
                allowSubstitutes = false;
              };
          in
          if hosts == { } then
            missing "nixosConfigurations or darwinConfigurations"
          else
            b.listToAttrs (
              b.attrValues (
                b.mapAttrs (name: host: {
                  name = "''${name}-evaluates";
                  value = instantiates name host;
                }) hosts
              )
            )
        else if kind == "checks" then
          pick "checks" (missing "checks")
        else if kind == "hydraJobs" then
          pick "hydraJobs" (missing "hydraJobs")
        else
          pick "hydraJobs" (pick "checks" (missing "hydraJobs or checks"));
      wanted = b.filter (name: name != "") (b.filter b.isString (b.split " " only));
      names = b.attrNames set;
      unknown = b.filter (name: !b.elem name names) wanted;
    in
    if unknown != [ ] then
      b.throw "hydra-jobs: not jobs of this flake: ''${b.concatStringsSep ", " unknown} (jobs: ''${b.concatStringsSep ", " names})"
    else if wanted == [ ] then
      set
    else
      b.listToAttrs (
        b.filter (job: b.elem job.name wanted) (
          b.attrValues (b.mapAttrs (name: value: { inherit name value; }) set)
        )
      )
  '';

  # The jobset's expression input must be a DIRECTORY holding the file
  # `nixexprpath` names: Hydra resolves that name inside the input's store
  # path. A bare file gives `jobs.nix` no directory to live in.
  jobExpression = pkgs.runCommand "hydra-exprs" { } ''
    mkdir -p "$out"
    cp ${jobsFile} "$out/jobs.nix"
  '';

  # GIT_CONFIG_GLOBAL of the evaluator: every GitHub URL of a mirrored owner
  # resolves to its Forgejo mirror (nix 2.35 runs the git CLI for git-type
  # inputs, so insteadOf applies; proven 2026-12-15 on this nix), and the
  # mirror answers with the read-only token held by git-credentials.
  gitConfig = pkgs.writeText "hydra-evaluator-gitconfig" ''
    [credential "${forgejoPublicUrl}"]
      helper = store --file ${gitCredentialsFile}
    [http]
      sslCAInfo = /etc/ssl/certs/ca-certificates.crt
    ${rewriteLines}
  '';

  # Root oneshot: creates the three secrets only this host ever sees (the
  # Forgejo push-webhook secret, the provisioner's Hydra password and the
  # builder's queue-runner token). Existing files are never rewritten.
  secrets = pkgs.writeShellApplication {
    name = "hydra-secrets";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
        set -euo pipefail
        umask 077
        dir=${secretsDir}
        install -d -m 0750 -o root -g hydra "$dir"

        # random_hex N: N bytes from the kernel RNG as lowercase hex.
        random_hex() { od -An -tx1 -N"$1" /dev/urandom | tr -d ' \n'; }

        # emit <file> <mode> <group>, content on stdin; an existing file is left alone.
        emit() {
          local file="$1" mode="$2" group="$3" tmp
          [ -s "$file" ] && return 0
          tmp="$(mktemp "$dir/.emit.XXXXXX")"
          cat > "$tmp"
          install -o root -g "$group" -m "$mode" "$tmp" "$file"
          unlink "$tmp"
          echo "hydra-secrets: created $(basename "$file")"
        }

        emit "$dir/webhooks.conf" 0440 hydra <<EOF
      <gitea>
        secret = $(random_hex 32)
      </gitea>
      EOF
        emit "$dir/provision-password" 0440 hydra < <(random_hex 32; echo)
        emit "$dir/builder.token" 0440 hydra < <(random_hex 32; echo)
    '';
  };

  # Mints (or revalidates) the two Forgejo access tokens of Hydra through the
  # Forgejo CLI, as the forgejo user: one read-only token for fetching
  # repositories, one with repository write for commit statuses and webhooks.
  forgejoToken = pkgs.writeShellApplication {
    name = "hydra-forgejo-token";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.curl
      pkgs.gnugrep
    ];
    text = ''
      set -euo pipefail
      umask 077
      state=${forgejoStateDir}
      url=${forgejoLocalUrl}
      forgejo=${lib.getExe forgejoPackage}

      mint() {
        # mint <name> <scopes>: keep a valid token, mint otherwise. The
        # token never reaches a command line: the probe header is a file.
        local name="$1" scopes="$2" staged="$state/$1.token" marker="$state/$1.token.scope"
        local need=1 candidate="" tmp header
        if [ -s "$staged" ]; then
          candidate="$(cat "$staged")"
          header="$(mktemp "$state/.probe.XXXXXX")"
          printf 'Authorization: token %s\n' "$candidate" > "$header"
          if [ "$(cat "$marker" 2>/dev/null || true)" != "$scopes" ]; then
            echo "hydra-forgejo-token: $name token scope changed, reminting"
          elif curl -sf --connect-timeout 3 --max-time 10 -H "@$header" \
            "$url/api/v1/repos/search?limit=1" >/dev/null 2>&1; then
            need=0
          else
            echo "hydra-forgejo-token: $name token no longer valid, reminting"
          fi
          unlink "$header"
        fi
        if [ "$need" -eq 0 ]; then
          echo "hydra-forgejo-token: $name token valid ($scopes)"
          return 0
        fi
        candidate="$("$forgejo" admin user generate-access-token \
          --username "${forgejoUser}" --token-name "$name-$(date +%s)-$$" \
          --scopes "$scopes" --raw)" || candidate=""
        printf '%s' "$candidate" | grep -qE '^[0-9a-f]{40}$' || {
          echo "hydra-forgejo-token: minting the $name token failed" >&2
          exit 1
        }
        tmp="$(mktemp "$staged.XXXXXX")"
        printf '%s' "$candidate" > "$tmp"
        install -m 0400 "$tmp" "$staged"
        unlink "$tmp"
        tmp="$(mktemp "$marker.XXXXXX")"
        printf '%s' "$scopes" > "$tmp"
        install -m 0444 "$tmp" "$marker"
        unlink "$tmp"
        echo "hydra-forgejo-token: minted the $name token ($scopes)"
      }

      mint hydra-ro read:repository
      mint hydra-rw write:repository
    '';
  };

  # Root half (`+` ExecStartPost of the token unit): moves the staged tokens
  # to where Hydra reads them. The read-only token becomes the evaluator's
  # git credential; the write token stays in the root-owned secrets
  # directory, readable by the hydra group only.
  forgejoTokenDeliver =
    giteaOwners:
    pkgs.writeShellApplication {
      name = "hydra-forgejo-token-deliver";
      runtimeInputs = [ pkgs.coreutils ];
      text = ''
        set -euo pipefail
        umask 077
        state=${forgejoStateDir}
        secrets=${secretsDir}
        evaldir=${evaluatorDir}
        install -d -m 0750 -o root -g hydra "$secrets"
        install -d -m 0750 -o hydra -g hydra "$evaldir"
        token_ro="$(cat "$state/hydra-ro.token")"
        token_rw="$(cat "$state/hydra-rw.token")"
        tmp="$(mktemp "$secrets/.deliver.XXXXXX")"

        printf '%s://%s:%s@%s\n' "${forgejoScheme}" "${forgejoUser}" "$token_ro" "${forgejoHost}" > "$tmp"
        install -o hydra -g hydra -m 0400 "$tmp" "${gitCredentialsFile}"
        unlink "$tmp"

        printf '%s' "$token_rw" > "$tmp"
        install -o root -g hydra -m 0440 "$tmp" "$secrets/forgejo-rw.token"
        unlink "$tmp"

        tmp="$(mktemp "$secrets/.deliver.XXXXXX")"
        set -- ${lib.escapeShellArgs giteaOwners}
        for owner in "$@"; do
          printf '%s = %s\n' "$owner" "$token_rw" >> "$tmp"
        done
        install -o root -g hydra -m 0440 "$tmp" "$secrets/gitea_authorization.conf"
        unlink "$tmp"
        echo "hydra-forgejo-token-deliver: tokens installed"
      '';
    };
}
