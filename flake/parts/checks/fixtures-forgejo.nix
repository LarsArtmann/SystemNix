# Behavioral fixtures for the forgejo staged-primary scripts and subvol
# migration (stubbed curl/gh/sqlite3 harnesses; see the original comments).
# Split out of flake.nix 2026-10-08.
{ root, ... }:
{
  perSystem =
    {
      pkgs,
      lib,
      ...
    }:
    {
      checks = {
        # Behavioral fixture tests for the forgejo staged-primary
        # scripts (plan M05/M06/M07): push-mirror attach, repo flip,
        # dead-mirror notice parsing. The scripts are
        # writeShellApplication outputs, whose runtimeInputs dirs sit
        # FIRST on PATH — plain PATH stubs CANNOT shadow them (the
        # DMS lesson). Fixtures therefore copy each wrapper and
        # sed-inject a stub dir at the FRONT of its PATH line.
        forgejo-scripts-fixture =
          let
            forgejoScripts = import (root + "/modules/nixos/services/_forgejo-scripts.nix") {
              inherit pkgs lib;
              config = {
                services = { };
              };
              primaryUser = "lars";
              cfg = {
                sshKeys = { };
              };
              forgejoPkg = pkgs.hello;
              forgejoUrl = "http://localhost:3000";
              stateDir = "/var/lib/forgejo";
              hostName = "fixture";
              runnerLabels = [ ];
              runnerConfigFile = pkgs.writeText "runner-config" "";
            };
          in
          pkgs.runCommand "forgejo-scripts-fixture"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils
                gnused
                gnugrep
                jq
                git
              ];
            }
            ''
              set -euo pipefail
              FIX=$(mktemp -d)
              STUB_BIN="$FIX/stub-bin"; mkdir -p "$STUB_BIN"
              STUB_HTTP="$FIX/http"; mkdir -p "$STUB_HTTP"
              STUB_STATE="$FIX/state"; mkdir -p "$STUB_STATE"
              export FIX STUB_HTTP STUB_STATE

              # ---- curl stub: METHOD+URL keyed responses under
              # $STUB_HTTP; per-key sequential counters serve
              # stateful scenarios (repo state changes across a flip).
              cat > "$STUB_BIN/curl" <<'STUBEOF'
              #!${pkgs.bash}/bin/bash
              method=GET; url=; out=; wcode=; data=; fail=0; payload=
              while [ $# -gt 0 ]; do
                case "$1" in
                  -X) method="$2"; shift 2 ;;
                  -o) out="$2"; shift 2 ;;
                  -w) wcode="$2"; shift 2 ;;
                  -d) data=1; payload="$2"; shift 2 ;;
                  --data-binary) data=1; payload="$2"; shift 2 ;;
                  -s*|-f*|-k|-L|--compressed) case "$1" in *f*) fail=1;; esac; shift ;;
                  -H|--connect-timeout|--max-time) shift 2 ;;
                  http*) url="$1"; shift ;;
                  *) shift ;;
                esac
              done
              # Transport-failure knob (2026-12-02): while $STUB_STATE/netfail
              # is > 0, every api.github.com call dies with exit
              # $STUB_STATE/netfailcode (default 35) BEFORE the per-key
              # counters, so a retried call still reads the same numbered
              # response. One failing call = one decrement.
              case "$url" in https://api.github.com*) ;; *) nofail=1 ;; esac
              if [ -z "''${nofail:-}" ] && [ -f "$STUB_STATE/netfail" ] && [ "$(cat "$STUB_STATE/netfail")" -gt 0 ]; then
                echo $(( $(cat "$STUB_STATE/netfail") - 1 )) > "$STUB_STATE/netfail"
                code=35
                [ -f "$STUB_STATE/netfailcode" ] && code=$(cat "$STUB_STATE/netfailcode")
                echo "curl: ($code) stubbed transport failure" >&2
                [ -n "$wcode" ] && printf 000
                exit "$code"
              fi
              # --data-binary @file (avatar POST payload): capture content
              case "$payload" in @*) [ -f "''${payload#@}" ] && payload=$(cat "''${payload#@}") ;; esac
              [ -n "$data" ] && [ "$method" = GET ] && method=POST
              key=$(printf '%s' "$url" | sed 's|https\{0,1\}://||; s|[^A-Za-z0-9._-]|_|g')
              base="$STUB_HTTP/''${key}.''${method}"
              n=0
              [ -f "$STUB_STATE/n.''${key}.''${method}" ] && n=$(cat "$STUB_STATE/n.''${key}.''${method}")
              n=$((n + 1)); echo "$n" > "$STUB_STATE/n.''${key}.''${method}"
              printf '%s' "''${payload:-}" > "$STUB_STATE/req.''${key}.''${method}.$n.json"
              code_file=""; body_file=""
              if [ -f "$base.$n.code" ]; then code_file="$base.$n.code"; body_file="$base.$n.body"
              elif [ -f "$base.code" ]; then code_file="$base.code"; body_file="$base.body"
              fi
              code=404
              [ -n "$code_file" ] && code=$(cat "$code_file")
              if [ "$code" -ge 400 ] && [ "$fail" = 1 ]; then exit 22; fi
              if [ -n "$out" ]; then [ -n "$body_file" ] && cat "$body_file" > "$out"
              elif [ -z "$wcode" ]; then [ -n "$body_file" ] && cat "$body_file"
              fi
              [ -n "$wcode" ] && printf '%s' "$code"
              exit 0
              STUBEOF
              chmod +x "$STUB_BIN/curl"

              # ---- gh stub: serves $STUB_HTTP/gh_<sanitized>.body
              cat > "$STUB_BIN/gh" <<'STUBEOF'
              #!${pkgs.bash}/bin/bash
              [ "''${1:-}" = "api" ] || { echo "gh stub: only api" >&2; exit 1; }
              key=gh_$(printf '%s' "''${2:-}" | sed 's|[^A-Za-z0-9._-]|_|g')
              if [ -f "$STUB_HTTP/$key.body" ]; then cat "$STUB_HTTP/$key.body"; exit 0; fi
              echo '{"message":"Not Found"}'
              exit 1
              STUBEOF
              chmod +x "$STUB_BIN/gh"

              # ---- sqlite3 stub: cats $STUB_SQLITE_OUT (env)
              cat > "$STUB_BIN/sqlite3" <<'STUBEOF'
              #!${pkgs.bash}/bin/bash
              [ -n "''${STUB_SQLITE_OUT:-}" ] && [ -f "$STUB_SQLITE_OUT" ] && cat "$STUB_SQLITE_OUT"
              exit 0
              STUBEOF
              chmod +x "$STUB_BIN/sqlite3"

              # PATH-inject the stub dir into a copy of a
              # writeShellApplication wrapper (runtimeInputs dirs
              # come first in the original PATH line).
              inject() {
                cp "$1" "$2"
                sed -i 's#^export PATH="#export PATH="'"$STUB_BIN"':#' "$2"
                chmod +x "$2"
              }
              PUSH="$FIX/forgejo-push-mirror"
              FLIP="$FIX/forgejo-flip-repo"
              MIRROR="$FIX/forgejo-mirror-github"
              RECON="$FIX/forgejo-reconcile-mirrors"
              HEALTH="$FIX/forgejo-mirror-health"
              CENSUS="$FIX/forgejo-census"
              AVATAR="$FIX/forgejo-avatar-sync"
              inject ${lib.getExe forgejoScripts.pushMirrorScript} "$PUSH"
              inject ${lib.getExe forgejoScripts.flipRepoScript} "$FLIP"
              inject ${lib.getExe forgejoScripts.mirrorGithubScript} "$MIRROR"
              inject ${lib.getExe forgejoScripts.reconcileMirrorsScript} "$RECON"
              inject ${lib.getExe forgejoScripts.mirrorHealthScript} "$HEALTH"
              inject ${lib.getExe forgejoScripts.censusScript} "$CENSUS"
              inject ${lib.getExe forgejoScripts.avatarSyncScript} "$AVATAR"
              SHADOW="$FIX/forgejo-release-shadow"
              inject ${lib.getExe forgejoScripts.releaseShadowScript} "$SHADOW"
              PROTECT="$FIX/forgejo-branch-protect"
              inject ${lib.getExe forgejoScripts.branchProtectScript} "$PROTECT"
              VERIFY="$FIX/forgejo-post-flip-verify"
              inject ${lib.getExe forgejoScripts.postFlipVerifyScript} "$VERIFY"
              BACKPULL="$FIX/forgejo-back-pull"
              inject ${lib.getExe forgejoScripts.backPullScript} "$BACKPULL"
              LOCKC="$FIX/forgejo-commit-graph-lock-clean"
              inject ${lib.getExe forgejoScripts.lockCleanScript} "$LOCKC"
              # The WAN gate exactly as the module builds it for a consumer,
              # with a 6s budget and a 1s poll so the budget legs stay fast.
              WANGATE="$FIX/fx-wait-wan"
              inject ${
                lib.getExe (
                  forgejoScripts.wanGateScript {
                    serviceName = "fx";
                    budgetSec = 6;
                    intervalSec = 1;
                  }
                )
              } "$WANGATE"

              # ---- git stub: rewrites the two forgejo/github HTTP origins
              # of the back-pull script to local bare repos under $FIX
              # (fj/ and gh/), then execs the REAL git — the script's
              # ls-remote parsing, ancestry verdicts and non-forced push run
              # against genuine repositories.
              cat > "$STUB_BIN/git" <<'STUBEOF'
              #!${pkgs.bash}/bin/bash
              real=git
              args=()
              gh=0
              for a in "''${@}"; do
                case "$a" in
                  http://localhost:3000/*) a="$FIX/fj/''${a#http://localhost:3000/}" ;;
                  https://github.com/*) gh=1; a="$FIX/gh/''${a#https://github.com/}" ;;
                esac
                args+=("$a")
              done
              # Transport-failure knob (2026-12-02): while
              # $STUB_STATE/gitnetfail is > 0, a GitHub-side call dies with
              # git's "Could not resolve host" text BEFORE reaching real git.
              if [ "$gh" = 1 ] && [ -f "$STUB_STATE/gitnetfail" ] && [ "$(cat "$STUB_STATE/gitnetfail")" -gt 0 ]; then
                echo $(( $(cat "$STUB_STATE/gitnetfail") - 1 )) > "$STUB_STATE/gitnetfail"
                echo "fatal: unable to access 'https://github.com/': Could not resolve host: github.com" >&2
                exit 128
              fi
              exec "$FIX/real-bin/git" "''${args[@]}"
              STUBEOF
              chmod +x "$STUB_BIN/git"
              mkdir -p "$FIX/real-bin"
              ln -s ${lib.getExe pkgs.git} "$FIX/real-bin/git"

              export FORGEJO_TOKEN=fxtok GITHUB_TOKEN=gxtok GITHUB_USER=LarsArtmann
              rc=0; capt=""
              # NOTE: capture var is `capt` — `out` is RESERVED (the
              # derivation output path); shadowing it made the final
              # `echo PASS > "$out"` redirect into a garbage filename.
              run() { capt=$("$@" 2>&1) && rc=0 || rc=$?; }
              need_rc() { [ "$rc" = "$2" ] || { echo "FAIL $1: rc=$rc want $2"; printf '%s\n' "$capt"; exit 1; }; }
              need_has() { printf '%s\n' "$capt" | grep -qF "$2" || { echo "FAIL $1: missing text: $2"; printf '%s\n' "$capt"; exit 1; }; }

              # ============ push-mirror (M05) ============
              export FORGEJO_CANONICAL_REPOS="push-happy"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_push-happy.GET.code"
              printf '{"mirror":false}' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_push-happy.GET.body"
              printf '[]' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_push-happy_push_mirrors.GET.code"
              printf '[]' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_push-happy_push_mirrors.GET.body"
              printf 201 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_push-happy_push_mirrors.POST.code"
              run "$PUSH"; need_rc push-happy 0; need_has push-happy "push mirror attached"
              # The M05 lesson, asserted: the POST MUST carry the
              # interval field (the old code 400'd 18/18 without it).
              grep -q '"interval": "8h"' "$STUB_STATE/req.localhost_3000_api_v1_repos_lars_push-happy_push_mirrors.POST.1.json" \
                || { echo "FAIL push-happy: POST payload lacks interval 8h"; cat "$STUB_STATE/req.localhost_3000_api_v1_repos_lars_push-happy_push_mirrors.POST.1.json"; exit 1; }

              export FORGEJO_CANONICAL_REPOS="push-stuck"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_push-stuck.GET.code"
              printf '{"mirror":true}' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_push-stuck.GET.body"
              run "$PUSH"; need_rc push-stuck 1; need_has push-stuck "still a PULL mirror"

              export FORGEJO_CANONICAL_REPOS="push-done"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_push-done.GET.code"
              printf '{"mirror":false}' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_push-done.GET.body"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_push-done_push_mirrors.GET.code"
              printf '[{"id":1}]' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_push-done_push_mirrors.GET.body"
              run "$PUSH"; need_rc push-done 0; need_has push-done "already attached"

              export FORGEJO_CANONICAL_REPOS="push-ghost"
              printf 404 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_push-ghost.GET.code"
              run "$PUSH"; need_rc push-ghost 1; need_has push-ghost "not found on forgejo"
              unset FORGEJO_CANONICAL_REPOS

              # ============ push-mirror discovery (2026-12-02) ============
              SEARCH=localhost_3000_api_v1_repos_search_limit_50_page_1_private_true
              SEARCH2=localhost_3000_api_v1_repos_search_limit_50_page_2_private_true
              mkrepo() { printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_$1.GET.code"; printf '{"mirror":false,"fork":false,"empty":false,"archived":false,"default_branch":"main"}' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_$1.GET.body"; }
              headfile() { # $1 = repo, $2 = side (fj|gh), $3 = sha ; default-branch head lookups
                if [ "$2" = fj ]; then k=localhost_3000_api_v1_repos_lars_$1_branches_main
                else k=api.github.com_repos_LarsArtmann_$1; printf '{"default_branch":"main"}' > "$STUB_HTTP/$k.GET.body"; k=api.github.com_repos_LarsArtmann_$1_git_ref_heads_main; fi
                printf 200 > "$STUB_HTTP/$k.GET.code"; printf '{"commit":{"id":"%s"},"object":{"sha":"%s"}}' "$3" "$3" > "$STUB_HTTP/$k.GET.body"; }
              twin() { printf 200 > "$STUB_HTTP/api.github.com_repos_LarsArtmann_$1.GET.code"; printf '{"default_branch":"main"}' > "$STUB_HTTP/api.github.com_repos_LarsArtmann_$1.GET.body"; }
              commit_ok() { printf 200 > "$STUB_HTTP/$1.GET.code"; printf '{}' > "$STUB_HTTP/$1.GET.body"; }
              printf 201 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_disc-same_push_mirrors.POST.code"
              printf 201 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_disc-ahead_push_mirrors.POST.code"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_search_limit_50_page_2_private_true.GET.code"
              printf '{"data":[]}' > "$STUB_HTTP/localhost_3000_api_v1_repos_search_limit_50_page_2_private_true.body"
              for r in disc-same disc-ahead disc-unrelated disc-only; do mkrepo "$r"; printf '[]' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_''${r}_push_mirrors.GET.body"; done
              # disc-same: identical heads -> twin proven -> attach
              twin disc-same; headfile disc-same fj aaaa; headfile disc-same gh aaaa
              # disc-ahead: forgejo ahead (GitHub head is an object forgejo has) -> attach
              twin disc-ahead; headfile disc-ahead fj bbbb; headfile disc-ahead gh aaaa
              commit_ok localhost_3000_api_v1_repos_lars_disc-ahead_git_commits_aaaa
              # disc-unrelated: same name, no shared commit -> REFUSED, no POST
              twin disc-unrelated; headfile disc-unrelated fj cccc; headfile disc-unrelated gh dddd
              # disc-only: no GitHub twin (404) -> forgejo-only, no POST
              headfile disc-only fj eeee
              cat > "$STUB_HTTP/$SEARCH.GET.body" <<'JSON'
              {"data":[
                {"name":"disc-same","mirror":false,"fork":false,"empty":false,"archived":false,"owner":{"login":"lars"}},
                {"name":"disc-ahead","mirror":false,"fork":false,"empty":false,"archived":false,"owner":{"login":"lars"}},
                {"name":"disc-unrelated","mirror":false,"fork":false,"empty":false,"archived":false,"owner":{"login":"lars"}},
                {"name":"disc-only","mirror":false,"fork":false,"empty":false,"archived":false,"owner":{"login":"lars"}},
                {"name":"disc-pull","mirror":true,"fork":false,"empty":false,"archived":false,"owner":{"login":"lars"}},
                {"name":"disc-org","mirror":false,"fork":false,"empty":false,"archived":false,"owner":{"login":"someone"}},
                {"name":"disc-has","mirror":false,"fork":false,"empty":false,"archived":false,"owner":{"login":"lars"}}
              ]}
              JSON
              printf 200 > "$STUB_HTTP/$SEARCH.GET.code"
              export FORGEJO_CANONICAL_REPOS="" FORGEJO_AUTO_PUSH_MIRRORS=1
              run "$PUSH"; need_rc discovery 0
              need_has discovery "disc-same: push mirror attached (discovered: same default-branch head"
              need_has discovery "disc-ahead: push mirror attached (discovered: forgejo holds the GitHub head"
              need_has discovery "disc-unrelated: GitHub twin shares no commit"
              need_has discovery "disc-only: native, no GitHub twin"
              [ -f "$STUB_STATE/req.localhost_3000_api_v1_repos_lars_disc-unrelated_push_mirrors.POST.1.json" ] && { echo "FAIL discovery: unrelated twin got a POST"; exit 1; }
              [ -f "$STUB_STATE/req.localhost_3000_api_v1_repos_lars_disc-only_push_mirrors.POST.1.json" ] && { echo "FAIL discovery: twinless repo got a POST"; exit 1; }
              # GitHub unreachable mid-discovery (transport failure, retries
              # spent) FAILS the run — it is never read as "no twin", and
              # nothing is attached in that run.
              printf 99 > "$STUB_STATE/netfail"
              FORGEJO_NET_TRIES=2 FORGEJO_NET_BACKOFF=0 run "$PUSH"; need_rc discovery-unreachable 1
              need_has discovery-unreachable "discovery: GitHub unreachable"
              [ -f "$STUB_STATE/req.localhost_3000_api_v1_repos_lars_disc-same_push_mirrors.POST.2.json" ] && { echo "FAIL discovery-unreachable: a POST went out in an unreachable run"; exit 1; }
              rm -f "$STUB_STATE/netfail"
              # A failed search page fails the run (never a silent no-op).
              printf 500 > "$STUB_HTTP/$SEARCH.GET.code"
              run "$PUSH"; need_rc discovery-search-fail 1; need_has discovery-search-fail "repo search page 1 failed"
              unset FORGEJO_CANONICAL_REPOS FORGEJO_AUTO_PUSH_MIRRORS

              # ============ back-pull (both-way sync, reverse leg) ============
              export FORGEJO_BACKPULL_CACHE="$FIX/bp-cache"
              BP=localhost_3000_api_v1_repos_lars_bp-repo_push_mirrors
              printf 200 > "$STUB_HTTP/$SEARCH.GET.code"
              printf '{"data":[{"name":"bp-repo","mirror":false,"fork":false,"empty":false,"archived":false,"owner":{"login":"lars"}}]}' > "$STUB_HTTP/$SEARCH.GET.body"
              printf 200 > "$STUB_HTTP/$BP.GET.code"
              printf '[{"remote_address":"https://github.com/LarsArtmann/bp-repo.git"}]' > "$STUB_HTTP/$BP.GET.body"
              mkrepo() { :; }
              export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
              seed() {
                rm -rf "$FIX/fj" "$FIX/gh" "$FIX/bp-cache" "$FIX/wt"; mkdir -p "$FIX/fj/lars" "$FIX/gh/LarsArtmann" "$FIX/wt"
                git -C "$FIX/wt" init -q -b main
                git -C "$FIX/wt" -c commit.gpgsign=false commit -q --allow-empty -m base
                git clone -q --bare "$FIX/wt" "$FIX/fj/lars/bp-repo.git"
                git clone -q --bare "$FIX/fj/lars/bp-repo.git" "$FIX/gh/LarsArtmann/bp-repo.git"
              }
              # 1. in sync -> nothing written
              seed; run "$BACKPULL"; need_rc bp-in-sync 0; need_has bp-in-sync "1 in sync, 0 branch(es) fast-forwarded"
              # 2. GitHub ahead by a fast-forward -> forgejo is fast-forwarded
              git -C "$FIX/wt" -c commit.gpgsign=false commit -q --allow-empty -m "github first"
              git -C "$FIX/wt" push -q "$FIX/gh/LarsArtmann/bp-repo.git" main
              run "$BACKPULL"; need_rc bp-ff 0; need_has bp-ff "fast-forwarded main from GitHub"
              [ "$(git -C "$FIX/fj/lars/bp-repo.git" rev-parse main)" = "$(git -C "$FIX/gh/LarsArtmann/bp-repo.git" rev-parse main)" ] || { echo "FAIL bp-ff: forgejo main not fast-forwarded"; exit 1; }
              run "$BACKPULL"; need_rc bp-ff-settled 0; need_has bp-ff-settled "1 in sync, 0 branch(es) fast-forwarded"
              # 3. forgejo ahead -> push-mirror sync triggered, GitHub untouched
              seed
              git -C "$FIX/wt" -c commit.gpgsign=false commit -q --allow-empty -m "forgejo first"
              git -C "$FIX/wt" push -q "$FIX/fj/lars/bp-repo.git" main
              before=$(git -C "$FIX/gh/LarsArtmann/bp-repo.git" rev-parse main)
              run "$BACKPULL"; need_rc bp-ahead 0; need_has bp-ahead "ahead of GitHub (push sync triggered)"
              [ "$(git -C "$FIX/gh/LarsArtmann/bp-repo.git" rev-parse main)" = "$before" ] || { echo "FAIL bp-ahead: back-pull wrote to GitHub"; exit 1; }
              [ -f "$STUB_STATE/req.localhost_3000_api_v1_repos_lars_bp-repo_push_mirrors-sync.POST.1.json" ] || { echo "FAIL bp-ahead: push-mirror sync was not triggered"; exit 1; }
              # 4. diverged -> exit 1, both sides untouched
              seed
              git -C "$FIX/wt" -c commit.gpgsign=false commit -q --allow-empty -m "forgejo side"
              git -C "$FIX/wt" push -q "$FIX/fj/lars/bp-repo.git" main
              git -C "$FIX/wt" -c commit.gpgsign=false reset -q --hard HEAD~1
              git -C "$FIX/wt" -c commit.gpgsign=false commit -q --allow-empty -m "github side"
              git -C "$FIX/wt" push -q "$FIX/gh/LarsArtmann/bp-repo.git" main
              fbefore=$(git -C "$FIX/fj/lars/bp-repo.git" rev-parse main); gbefore=$(git -C "$FIX/gh/LarsArtmann/bp-repo.git" rev-parse main)
              run "$BACKPULL"; need_rc bp-diverged 1; need_has bp-diverged "DIVERGED"
              [ "$(git -C "$FIX/fj/lars/bp-repo.git" rev-parse main)" = "$fbefore" ] && [ "$(git -C "$FIX/gh/LarsArtmann/bp-repo.git" rev-parse main)" = "$gbefore" ] || { echo "FAIL bp-diverged: a diverged ref was rewritten"; exit 1; }
              # 5. a GitHub-only branch is reported, never created on forgejo
              seed
              git -C "$FIX/wt" push -q "$FIX/gh/LarsArtmann/bp-repo.git" main:feature-x
              run "$BACKPULL"; need_rc bp-gh-only 0; need_has bp-gh-only "1 branch(es) exist only on GitHub (report only)"
              git -C "$FIX/fj/lars/bp-repo.git" show-ref --verify -q refs/heads/feature-x && { echo "FAIL bp-gh-only: GitHub-only branch was created on forgejo"; exit 1; }
              # 6. credentials never appear in a git argv
              rm -f "$STUB_STATE/git-argv"; sed -i 's#\t*real=git#\tprintf "%s\\n" "$*" >> "$STUB_STATE/git-argv"; real=git#' "$STUB_BIN/git"
              seed; run "$BACKPULL"; need_rc bp-argv 0
              grep -q "$GITHUB_TOKEN" "$STUB_STATE/git-argv" && { echo "FAIL bp-argv: GitHub token in git argv"; exit 1; }
              grep -q "$FORGEJO_TOKEN" "$STUB_STATE/git-argv" && { echo "FAIL bp-argv: forgejo token in git argv"; exit 1; }
              # 7. a failed ref listing fails the run (never a silent in-sync)
              seed; rm -rf "$FIX/gh"
              run "$BACKPULL"; need_rc bp-ls-fail 1; need_has bp-ls-fail "GitHub ref listing failed"
              # (still ONE attempt: a missing path is not network-class, so
              # net_git reports it final and no backoff is spent)
              grep -q "retry" <<<"$capt" && { echo "FAIL bp-ls-fail: a final failure was retried"; exit 1; }
              # 8. a transient GitHub failure (name not resolved) is retried,
              #    not reported: two dead calls, then the real listing
              seed; printf 2 > "$STUB_STATE/gitnetfail"
              FORGEJO_NET_TRIES=3 FORGEJO_NET_BACKOFF=0 run "$BACKPULL"; need_rc bp-netretry 0; need_has bp-netretry "1 in sync"
              need_has bp-netretry "GitHub ref listing LarsArtmann/bp-repo failed (exit 128), retry 1/2"
              [ "$(cat "$STUB_STATE/gitnetfail")" = 0 ] || { echo "FAIL bp-netretry: knob not decremented"; exit 1; }
              # 9. retries exhausted: the listing failure surfaces as in leg 7
              seed; printf 99 > "$STUB_STATE/gitnetfail"
              FORGEJO_NET_TRIES=2 FORGEJO_NET_BACKOFF=0 run "$BACKPULL"; need_rc bp-netexhaust 1; need_has bp-netexhaust "GitHub ref listing failed"
              [ "$(cat "$STUB_STATE/gitnetfail")" = 97 ] || { echo "FAIL bp-netexhaust: expected exactly 2 attempts, got $((99 - $(cat "$STUB_STATE/gitnetfail")))"; exit 1; }
              # 10. one exhausted retry ends the backoff for the WHOLE run: the
              #     next repo's listing gets one attempt, not its own backoff
              #     (44 repos times 75s would outrun the unit's ceiling).
              seed; git clone -q --bare "$FIX/fj/lars/bp-repo.git" "$FIX/fj/lars/bp-repo2.git"
              cat > "$STUB_HTTP/$SEARCH.GET.body" <<'JSON'
              {"data":[
                {"name":"bp-repo","mirror":false,"fork":false,"empty":false,"archived":false,"owner":{"login":"lars"}},
                {"name":"bp-repo2","mirror":false,"fork":false,"empty":false,"archived":false,"owner":{"login":"lars"}}
              ]}
              JSON
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_bp-repo2_push_mirrors.GET.code"
              printf '[{"remote_address":"https://github.com/LarsArtmann/bp-repo2.git"}]' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_bp-repo2_push_mirrors.GET.body"
              printf 99 > "$STUB_STATE/gitnetfail"
              FORGEJO_NET_TRIES=2 FORGEJO_NET_BACKOFF=0 run "$BACKPULL"; need_rc bp-breaker 1
              need_has bp-breaker "GitHub ref listing LarsArtmann/bp-repo failed 2 time(s) (exit 128) — later calls in this run get one attempt"
              need_has bp-breaker "GitHub ref listing LarsArtmann/bp-repo2 failed (exit 128) — offline since the retry before this one"
              [ "$(cat "$STUB_STATE/gitnetfail")" = 96 ] || { echo "FAIL bp-breaker: expected 2 + 1 attempts, got $((99 - $(cat "$STUB_STATE/gitnetfail")))"; exit 1; }
              rm -f "$STUB_STATE/gitnetfail"
              printf '{"data":[{"name":"bp-repo","mirror":false,"fork":false,"empty":false,"archived":false,"owner":{"login":"lars"}}]}' > "$STUB_HTTP/$SEARCH.GET.body"
              unset FORGEJO_BACKPULL_CACHE

              # ============ stale lock cleaner ============
              export FORGEJO_REPO_ROOT="$FIX/lockroot"
              R1="$FIX/lockroot/lars/old.git"; R2="$FIX/lockroot/lars/fresh.git"; R3="$FIX/lockroot/lars/busy.git"
              for r in "$R1" "$R2" "$R3"; do mkdir -p "$r/objects/info/commit-graphs" "$r/objects/info"; done
              touch -d '2 days ago' "$R1/objects/info/commit-graph.lock"
              touch -d '2 days ago' "$R1/objects/info/commit-graphs/commit-graph-chain.lock"
              touch "$R2/objects/info/commit-graph.lock"
              touch -d '2 days ago' "$R3/objects/info/commit-graph.lock"
              mkdir -p "$R3/refs/heads"; touch -d '2 days ago' "$R3/refs/heads/main.lock"
              mkfifo "$R3/hold.fifo"
              bash -c 'read -r -d "" _ < "$0/hold.fifo"' "$R3" & BUSY=$!
              sleep 0.2
              run "$LOCKC"; need_rc lock 0; need_has lock "removed 2 stale lock(s), 1 in use"
              [ ! -e "$R1/objects/info/commit-graph.lock" ] && [ ! -e "$R1/objects/info/commit-graphs/commit-graph-chain.lock" ] || { echo "FAIL lock: stale lock survived"; exit 1; }
              [ -e "$R2/objects/info/commit-graph.lock" ] || { echo "FAIL lock: a fresh lock was removed"; exit 1; }
              [ -e "$R3/objects/info/commit-graph.lock" ] || { echo "FAIL lock: a lock of a busy repo was removed"; exit 1; }
              [ -e "$R3/refs/heads/main.lock" ] || { echo "FAIL lock: a refs lock (not the commit-graph class) was removed"; exit 1; }
              kill "$BUSY" 2>/dev/null || true; wait "$BUSY" 2>/dev/null || true
              run "$LOCKC"; need_rc lock-idle 0; need_has lock-idle "removed 1 stale lock(s), 0 in use"
              [ ! -e "$R3/objects/info/commit-graph.lock" ] || { echo "FAIL lock-idle: the lock survived once the repo went idle"; exit 1; }
              run "$LOCKC"; need_rc lock-clean 0; need_has lock-clean "removed 0 stale lock(s)"
              unset FORGEJO_REPO_ROOT

              # ============ flip (M06) ============
              BASE=gh_repos_LarsArtmann_flip-pilot.body
              printf '{"default_branch":"main","open_issues_count":3,"private":true,"description":"d"}' > "$STUB_HTTP/$BASE"
              FJ=localhost_3000_api_v1_repos_lars_flip-pilot
              # 3 sequential GET states: dry-run precondition (mirror),
              # happy-run precondition (mirror), post-migrate (native).
              printf 200 > "$STUB_HTTP/$FJ.GET.1.code"
              printf '{"owner":{"login":"lars"},"mirror":true}' > "$STUB_HTTP/$FJ.GET.1.body"
              printf 200 > "$STUB_HTTP/$FJ.GET.2.code"
              printf '{"owner":{"login":"lars"},"mirror":true}' > "$STUB_HTTP/$FJ.GET.2.body"
              printf 200 > "$STUB_HTTP/$FJ.GET.3.code"
              # open_pr_counter REQUIRED: the flip verify compares
              # issues+PRs like-for-like (gogenfilter fix 2026-10-25);
              # jq -r on a missing field yields "null" and the script's
              # arithmetic dies under set -u ("null: unbound variable").
              printf '{"owner":{"login":"lars"},"mirror":false,"default_branch":"main","open_issues_count":3,"open_pr_counter":0}' > "$STUB_HTTP/$FJ.GET.3.body"
              printf 204 > "$STUB_HTTP/$FJ.DELETE.1.code"
              MIG=localhost_3000_api_v1_repos_migrate.POST
              printf 201 > "$STUB_HTTP/$MIG.1.code"
              PM="$FJ"_push_mirrors
              printf 200 > "$STUB_HTTP/$PM.GET.1.code"; printf '[]' > "$STUB_HTTP/$PM.GET.1.body"
              printf 201 > "$STUB_HTTP/$PM.POST.1.code"
              printf 200 > "$STUB_HTTP/$PM.GET.2.code"; printf '[{"id":7}]' > "$STUB_HTTP/$PM.GET.2.body"

              run "$FLIP" flip-pilot --dry-run; need_rc flip-dry 0; need_has flip-dry "DRY RUN"
              run "$FLIP" flip-pilot; need_rc flip-happy 0; need_has flip-happy "FLIPPED flip-pilot"
              # the migrate payload must declare the GitHub service:
              # service "git" silently skips issue/PR import (the
              # 2026-10-16 eventcatalog-hub flip lost its closed history)
              mig_service=$(jq -r '.service' "$STUB_STATE/req.$MIG.1.json")
              [ "$mig_service" = "github" ] || {
                echo "FAIL migrate-payload: service=$mig_service want github"
                exit 1
              }
              # sequential counters advanced by the dry-run's GETs: the
              # happy path consumed .2 for the repo GET — re-arm both
              # for the failure scenarios with fresh names.

              # refuse: native repo
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_flip-native.GET.1.code"
              printf '{"owner":{"login":"lars"},"mirror":false}' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_flip-native.GET.1.body"
              run "$FLIP" flip-native; need_rc flip-native 1; need_has flip-native "NOT a pull mirror"

              # refuse: pending reconcile verdict
              RD="$FIX/reconcile"; mkdir -p "$RD"
              printf 'flip-pending\n' > "$RD/pending-deletes.txt"
              export FORGEJO_RECONCILE_STATE_DIR="$RD"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_flip-pending.GET.1.code"
              printf '{"owner":{"login":"lars"},"mirror":true}' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_flip-pending.GET.1.body"
              run "$FLIP" flip-pending; need_rc flip-pending 1; need_has flip-pending "pending reconcile verdict"
              unset FORGEJO_RECONCILE_STATE_DIR

              # mid-flip failure: migrate 422 AFTER the delete
              printf '{"default_branch":"main","open_issues_count":0,"private":false,"description":""}' \
                > "$STUB_HTTP/gh_repos_LarsArtmann_flip-mid.body"
              FJM=localhost_3000_api_v1_repos_lars_flip-mid
              printf 200 > "$STUB_HTTP/$FJM.GET.1.code"
              printf '{"owner":{"login":"lars"},"mirror":true}' > "$STUB_HTTP/$FJM.GET.1.body"
              printf 204 > "$STUB_HTTP/$FJM.DELETE.1.code"
              printf 422 > "$STUB_HTTP/localhost_3000_api_v1_repos_migrate.POST.2.code"
              run "$FLIP" flip-mid; need_rc flip-mid 1; need_has flip-mid "mirror already deleted"
              # the migrate POST counter advanced — the mirror section
              # below continues it at .3 (flip used .1/.2).

              # ============ reinterval (converger, 2026-10-12) ============
              REINT="$FIX/forgejo-reinterval-mirrors"
              inject ${lib.getExe forgejoScripts.reintervalScript} "$REINT"
              # strike state + textfile dir are redirected for every run
              # (the default state dir lives under $HOME, unwritable here)
              RI="$FIX/reinterval-state"
              mkdir -p "$RI" "$FIX/reinterval-tf"
              export FORGEJO_REINTERVAL_STATE_DIR="$RI"
              export FORGEJO_MIRROR_TEXTFILE_DIR="$FIX/reinterval-tf"
              FJL=localhost_3000_api_v1_user_repos_limit_50_page_1.GET
              # numbered .1 here; the reconcile section below only defines
              # the unnumbered fallback, so its runs continue at .2+
              printf 200 > "$STUB_HTTP/$FJL.1.code"
              cat > "$STUB_HTTP/$FJL.1.body" <<'JEOF'
              [
                {"owner":{"login":"lars"},"mirror":true,"name":"SystemNix","mirror_interval":"8h0m0s"},
                {"owner":{"login":"lars"},"mirror":true,"name":"new-repo","mirror_interval":"2h0m0s"},
                {"owner":{"login":"lars"},"mirror":false,"name":"native-repo","mirror_interval":""},
                {"owner":{"login":"lars"},"mirror":true,"name":"unset-interval","mirror_interval":""},
                {"owner":{"login":"Artmann-Minecraft"},"mirror":true,"name":"DarkBlocks","mirror_interval":"8h0m0s"}
              ]
              JEOF
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_SystemNix.PATCH.code"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_unset-interval.PATCH.code"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_Artmann-Minecraft_DarkBlocks.PATCH.code"
              run "$REINT"; need_rc reint1 0
              need_has reint1 "checked=4 patched=3 already-at-target=1 failed=0"
              # the 8h and empty-interval mirrors get PATCHed to 2h; the
              # 2h mirror and the native (non-mirror) repo are untouched
              for rk in lars_SystemNix lars_unset-interval Artmann-Minecraft_DarkBlocks; do
                grep -q '"mirror_interval":"2h"' "$STUB_STATE/req.localhost_3000_api_v1_repos_$rk.PATCH.1.json" \
                  || { echo "FAIL reinterval: PATCH payload $rk"; cat "$STUB_STATE/req.localhost_3000_api_v1_repos_$rk.PATCH.1.json"; exit 1; }
              done
              [ ! -f "$STUB_STATE/req.localhost_3000_api_v1_repos_lars_new-repo.PATCH.1.json" ] \
                || { echo "FAIL reinterval: already-converged repo was PATCHed"; exit 1; }
              [ ! -f "$STUB_STATE/req.localhost_3000_api_v1_repos_lars_native-repo.PATCH.1.json" ] \
                || { echo "FAIL reinterval: non-mirror repo was PATCHed"; exit 1; }

              # PATCH failure, strike 1: warn + counted, the run still succeeds
              # (N-strike de-escalation, docs/todo/services.md)
              printf 200 > "$STUB_HTTP/$FJL.2.code"
              printf '[{"owner":{"login":"lars"},"mirror":true,"name":"flaky","mirror_interval":"8h0m0s"}]' > "$STUB_HTTP/$FJL.2.body"
              printf 500 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_flaky.PATCH.code"
              run "$REINT"; need_rc reint-strike1 0
              need_has reint-strike1 "PATCH lars/flaky failed (HTTP 500) — retried next run"
              need_has reint-strike1 "strike 1 of 3"
              need_has reint-strike1 "checked=1 patched=0 already-at-target=0 failed=1"
              grep -qx '1' "$RI/lars__flaky" || { echo "FAIL reinterval: strike file after strike 1"; cat "$RI/lars__flaky"; exit 1; }

              # strike 2: still a success for the unit
              printf 200 > "$STUB_HTTP/$FJL.3.code"
              printf '[{"owner":{"login":"lars"},"mirror":true,"name":"flaky","mirror_interval":"8h0m0s"}]' > "$STUB_HTTP/$FJL.3.body"
              run "$REINT"; need_rc reint-strike2 0
              need_has reint-strike2 "strike 2 of 3"

              # fail-fail-pass resets the counter: the next single failure is strike 1 again
              printf 200 > "$STUB_HTTP/$FJL.4.code"
              printf '[{"owner":{"login":"lars"},"mirror":true,"name":"flaky","mirror_interval":"8h0m0s"}]' > "$STUB_HTTP/$FJL.4.body"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_flaky.PATCH.code"
              run "$REINT"; need_rc reint-recover 0
              need_has reint-recover "checked=1 patched=1 already-at-target=0 failed=0 quarantined=0"
              [ ! -f "$RI/lars__flaky" ] || { echo "FAIL reinterval: a 200 must clear the strike file"; exit 1; }
              printf 500 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_flaky.PATCH.code"
              printf 200 > "$STUB_HTTP/$FJL.5.code"
              cp "$STUB_HTTP/$FJL.4.body" "$STUB_HTTP/$FJL.5.body"
              run "$REINT"; need_rc reint-reset 0
              need_has reint-reset "strike 1 of 3"

              # the 3rd consecutive failure is the one loud run (the alert)
              printf 200 > "$STUB_HTTP/$FJL.6.code"
              cp "$STUB_HTTP/$FJL.4.body" "$STUB_HTTP/$FJL.6.body"
              run "$REINT"; need_rc reint-strike2b 0
              printf 200 > "$STUB_HTTP/$FJL.7.code"
              cp "$STUB_HTTP/$FJL.4.body" "$STUB_HTTP/$FJL.7.body"
              run "$REINT"; need_rc reint-loud 1
              need_has reint-loud "3 runs in a row"
              grep -q '^forgejo_mirror_reinterval_loud_failures 1$' "$FIX/reinterval-tf/forgejo_mirror_reinterval.prom" \
                || { echo "FAIL reinterval: loud-failure metric not published"; cat "$FIX/reinterval-tf/forgejo_mirror_reinterval.prom"; exit 1; }

              # from the 4th failure on the repo is quarantined: probe, WARN, metric, rc 0
              printf 200 > "$STUB_HTTP/$FJL.8.code"
              cp "$STUB_HTTP/$FJL.4.body" "$STUB_HTTP/$FJL.8.body"
              run "$REINT"; need_rc reint-quarantined 0
              need_has reint-quarantined "quarantined"
              need_has reint-quarantined "failed=1 quarantined=1"
              grep -q '^forgejo_mirror_reinterval_quarantined 1$' "$FIX/reinterval-tf/forgejo_mirror_reinterval.prom" \
                || { echo "FAIL reinterval: quarantine metric not published"; cat "$FIX/reinterval-tf/forgejo_mirror_reinterval.prom"; exit 1; }
              unset FORGEJO_MIRROR_TEXTFILE_DIR
              # non-array listing dies loud (phantom-green guard)
              printf 200 > "$STUB_HTTP/$FJL.9.code"
              printf '{"message":"token expired"}' > "$STUB_HTTP/$FJL.9.body"
              run "$REINT"; need_rc reint3 1; need_has reint3 "did not return an array"
              unset FORGEJO_REINTERVAL_STATE_DIR
              # one PATCH per listing run that reached the PATCH: strikes 1, 2,
              # recovery, reset-strike-1, strike-2, loud, quarantined = 7 PATCHes
              # on flaky, none for the failed listing
              flaky_patches=$(ls "$STUB_STATE" | grep -c '^req.localhost_3000_api_v1_repos_lars_flaky.PATCH.[0-9]*.json$')
              [ "$flaky_patches" = 7 ] || { echo "FAIL reinterval: PATCH request count on flaky is $flaky_patches, want 7 (the failed listing must not PATCH)"; exit 1; }

              # ============ mirror-github (org-inclusive, 2026-10-02) ============
              GH_USER_REPOS=api.github.com_user_repos_visibility_all_affiliation_owner_per_page_100_page_1.GET
              GH_ORGS=api.github.com_user_orgs_per_page_100_page_1.GET
              GH_ARTM=api.github.com_orgs_Artmann-Minecraft_repos_type_all_per_page_100_page_1.GET
              GH_FRESH=api.github.com_orgs_fresh-org_repos_type_all_per_page_100_page_1.GET
              MIGR=localhost_3000_api_v1_repos_migrate.POST

              printf 200 > "$STUB_HTTP/$GH_USER_REPOS.1.code"
              cat > "$STUB_HTTP/$GH_USER_REPOS.1.body" <<'JEOF'
              [{"name":"SystemNix","clone_url":"https://github.com/LarsArtmann/SystemNix","private":true,"description":"d"},{"name":"new-repo","clone_url":"https://github.com/LarsArtmann/new-repo","private":false,"description":""}]
              JEOF
              printf 200 > "$STUB_HTTP/$GH_ORGS.1.code"
              printf '[{"login":"Artmann-Minecraft"},{"login":"fresh-org"}]' > "$STUB_HTTP/$GH_ORGS.1.body"
              printf 200 > "$STUB_HTTP/$GH_ARTM.1.code"
              printf '[{"name":"DarkBlocks","clone_url":"https://github.com/Artmann-Minecraft/DarkBlocks","private":true,"description":"x"}]' > "$STUB_HTTP/$GH_ARTM.1.body"
              printf 200 > "$STUB_HTTP/$GH_FRESH.1.code"
              printf '[{"name":"org-repo","clone_url":"https://github.com/fresh-org/org-repo","private":true,"description":""}]' > "$STUB_HTTP/$GH_FRESH.1.body"

              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_user.GET.code"
              printf '{"id":1}' > "$STUB_HTTP/localhost_3000_api_v1_user.GET.body"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_SystemNix.GET.code"
              printf '{"id":2,"mirror":true}' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_SystemNix.GET.body"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_orgs_Artmann-Minecraft.GET.code"
              printf '{"id":7}' > "$STUB_HTTP/localhost_3000_api_v1_orgs_Artmann-Minecraft.GET.body"
              printf 404 > "$STUB_HTTP/localhost_3000_api_v1_orgs_fresh-org.GET.1.code"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_orgs_fresh-org.GET.2.code"
              printf '{"id":9}' > "$STUB_HTTP/localhost_3000_api_v1_orgs_fresh-org.GET.2.body"
              printf 201 > "$STUB_HTTP/localhost_3000_api_v1_orgs.POST.code"
              printf '{}' > "$STUB_HTTP/localhost_3000_api_v1_orgs.POST.body"
              printf 201 > "$STUB_HTTP/$MIGR.3.code"
              printf '{}' > "$STUB_HTTP/$MIGR.3.body"
              printf 201 > "$STUB_HTTP/$MIGR.4.code"
              printf '{}' > "$STUB_HTTP/$MIGR.4.body"
              printf 201 > "$STUB_HTTP/$MIGR.5.code"
              printf '{}' > "$STUB_HTTP/$MIGR.5.body"

              run "$MIRROR"; need_rc mirror-happy 0
              need_has mirror-happy "Already mirrored: lars/SystemNix"
              need_has mirror-happy "Created mirror: lars/new-repo"
              need_has mirror-happy "Created forgejo org: fresh-org"
              need_has mirror-happy "Created mirror: Artmann-Minecraft/DarkBlocks"
              need_has mirror-happy "Created mirror: fresh-org/org-repo"
              need_has mirror-happy "2 user + 2 org"
              # migrate payloads: user repo under uid 1, org repos under
              # the resolved org uids (7 / 9)
              grep -q '"uid": 1' "$STUB_STATE/req.$MIGR.3.json" || { echo "FAIL mirror: user migrate uid"; cat "$STUB_STATE/req.$MIGR.3.json"; exit 1; }
              grep -q '"uid": 7' "$STUB_STATE/req.$MIGR.4.json" || { echo "FAIL mirror: ArtM migrate uid"; cat "$STUB_STATE/req.$MIGR.4.json"; exit 1; }
              grep -q '"uid": 9' "$STUB_STATE/req.$MIGR.5.json" || { echo "FAIL mirror: fresh-org migrate uid"; cat "$STUB_STATE/req.$MIGR.5.json"; exit 1; }
              grep -q '"username": "fresh-org"' "$STUB_STATE/req.localhost_3000_api_v1_orgs.POST.1.json" \
                || { echo "FAIL mirror: org create payload"; cat "$STUB_STATE/req.localhost_3000_api_v1_orgs.POST.1.json"; exit 1; }

              # rate limit: non-array user listing dies loud
              printf 200 > "$STUB_HTTP/$GH_USER_REPOS.2.code"
              printf '{"message":"rate limited"}' > "$STUB_HTTP/$GH_USER_REPOS.2.body"
              run "$MIRROR"; need_rc mirror-rl 1; need_has mirror-rl "did not return an array"

              # org listing failure dies loud too
              printf 200 > "$STUB_HTTP/$GH_USER_REPOS.3.code"
              printf '[]' > "$STUB_HTTP/$GH_USER_REPOS.3.body"
              printf 200 > "$STUB_HTTP/$GH_ORGS.2.code"
              printf '{"message":"bad credentials"}' > "$STUB_HTTP/$GH_ORGS.2.body"
              run "$MIRROR"; need_rc mirror-orgfail 1; need_has mirror-orgfail "org listing"

              # ============ GitHub transport retry + WAN gate (2026-12-02) ============
              # The GitHub calls ride net_retry (netRetryPrelude): a transport
              # failure (curl 6 name not resolved, 35 TLS; git 128 "Could not
              # resolve host") is retried with backoff, an HTTP error body is
              # an answer. The counter state below continues the three mirror
              # runs above (user repos .4, orgs .3).
              printf 200 > "$STUB_HTTP/$GH_USER_REPOS.4.code"; printf '[]' > "$STUB_HTTP/$GH_USER_REPOS.4.body"
              printf 200 > "$STUB_HTTP/$GH_ORGS.3.code"; printf '[]' > "$STUB_HTTP/$GH_ORGS.3.body"
              printf 2 > "$STUB_STATE/netfail"; printf 6 > "$STUB_STATE/netfailcode"
              FORGEJO_NET_TRIES=3 FORGEJO_NET_BACKOFF=0 run "$MIRROR"; need_rc mirror-netretry 0
              need_has mirror-netretry "GitHub API GET https://api.github.com/user/repos?visibility=all&affiliation=owner&per_page=100&page=1 failed (exit 6), retry 1/2"
              need_has mirror-netretry "retry 2/2"
              [ "$(cat "$STUB_STATE/netfail")" = 0 ] || { echo "FAIL mirror-netretry: knob not decremented"; exit 1; }
              # retries exhausted: ONE closing line and exit 1, never curl's bare 35
              printf 99 > "$STUB_STATE/netfail"; printf 35 > "$STUB_STATE/netfailcode"
              FORGEJO_NET_TRIES=2 FORGEJO_NET_BACKOFF=0 run "$MIRROR"; need_rc mirror-netexhaust 1
              need_has mirror-netexhaust "Error: GitHub API GET https://api.github.com/user/repos?visibility=all&affiliation=owner&per_page=100&page=1 failed 2 time(s) (exit 35)"
              [ "$(cat "$STUB_STATE/netfail")" = 97 ] || { echo "FAIL mirror-netexhaust: expected exactly 2 attempts, got $((99 - $(cat "$STUB_STATE/netfail")))"; exit 1; }
              # an HTTP error body is an answer (exit 0): the array guard
              # fires at once and nothing is retried
              rm -f "$STUB_STATE/netfail" "$STUB_STATE/netfailcode"
              before=$(cat "$STUB_STATE/n.$GH_USER_REPOS")
              printf 200 > "$STUB_HTTP/$GH_USER_REPOS.$((before + 1)).code"; printf '{"message":"rate limited"}' > "$STUB_HTTP/$GH_USER_REPOS.$((before + 1)).body"
              FORGEJO_NET_TRIES=3 FORGEJO_NET_BACKOFF=0 run "$MIRROR"; need_rc mirror-netanswer 1; need_has mirror-netanswer "did not return an array"
              after=$(cat "$STUB_STATE/n.$GH_USER_REPOS")
              [ "$after" = $((before + 1)) ] || { echo "FAIL mirror-netanswer: an HTTP error was retried ($before -> $after calls)"; exit 1; }
              rm -f "$STUB_STATE/netfail" "$STUB_STATE/netfailcode"
              # WAN gate: reachable at once; two dead probes absorbed; budget
              # spent -> one closing line and exit 1. Any HTTP status counts
              # as reachable (the probe is unauthenticated by design).
              printf 200 > "$STUB_HTTP/api.github.com_.GET.code"
              run "$WANGATE"; need_rc wan-ok 0; need_has wan-ok "fx: GitHub reachable (HTTP 200"
              printf 2 > "$STUB_STATE/netfail"; printf 35 > "$STUB_STATE/netfailcode"
              run "$WANGATE"; need_rc wan-flaky 0
              need_has wan-flaky "fx: GitHub not reachable yet (curl exit 35)"
              need_has wan-flaky "fx: GitHub reachable (HTTP 200"
              printf 99 > "$STUB_STATE/netfail"
              run "$WANGATE"; need_rc wan-dead 1
              need_has wan-dead "fx: GitHub unreachable after 6s (last curl exit 35)"
              rm -f "$STUB_STATE/netfail" "$STUB_STATE/netfailcode"
              printf 404 > "$STUB_HTTP/api.github.com_.GET.code"
              run "$WANGATE"; need_rc wan-404 0; need_has wan-404 "fx: GitHub reachable (HTTP 404"

              # ============ reconcile (pair-keyed, org-aware) ============
              export XDG_STATE_HOME="$FIX/xdgstate"; rm -rf "$XDG_STATE_HOME"; mkdir -p "$XDG_STATE_HOME"
              TF_R="$FIX/tfr"; mkdir -p "$TF_R"
              export FORGEJO_MIRROR_TEXTFILE_DIR="$TF_R"

              # unnumbered fallbacks for every listing key (numbered
              # .1-.3 consumed above; reconcile runs use .4+)
              printf 200 > "$STUB_HTTP/$GH_USER_REPOS.code"
              cat > "$STUB_HTTP/$GH_USER_REPOS.body" <<'JEOF'
              [{"owner":{"login":"LarsArtmann"},"name":"SystemNix"},{"owner":{"login":"LarsArtmann"},"name":"new-repo"},{"owner":{"login":"LarsArtmann"},"name":"renamed-repo"}]
              JEOF
              printf 200 > "$STUB_HTTP/$GH_ORGS.code"
              printf '[{"login":"Artmann-Minecraft"},{"login":"fresh-org"}]' > "$STUB_HTTP/$GH_ORGS.body"
              printf 200 > "$STUB_HTTP/$GH_ARTM.code"
              printf '[{"name":"DarkBlocks"}]' > "$STUB_HTTP/$GH_ARTM.body"
              # reconcile lowercases org logins for its namespace map, so
              # its canonical org-repos fetches hit the lowercase URL key
              printf 200 > "$STUB_HTTP/api.github.com_orgs_artmann-minecraft_repos_type_all_per_page_100_page_1.GET.code"
              printf '[{"name":"DarkBlocks"}]' > "$STUB_HTTP/api.github.com_orgs_artmann-minecraft_repos_type_all_per_page_100_page_1.GET.body"
              printf 200 > "$STUB_HTTP/$GH_FRESH.code"
              printf '[{"name":"org-repo"}]' > "$STUB_HTTP/$GH_FRESH.body"

              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_user_repos_limit_50_page_1.GET.code"
              cat > "$STUB_HTTP/localhost_3000_api_v1_user_repos_limit_50_page_1.GET.body" <<'JEOF'
              [
                {"owner":{"login":"lars"},"mirror":true,"name":"SystemNix"},
                {"owner":{"login":"lars"},"mirror":true,"name":"new-repo"},
                {"owner":{"login":"lars"},"mirror":true,"name":"renamed-repo"},
                {"owner":{"login":"lars"},"mirror":true,"name":"old-name"},
                {"owner":{"login":"lars"},"mirror":true,"name":"moved-repo"},
                {"owner":{"login":"Artmann-Minecraft"},"mirror":true,"name":"DarkBlocks"},
                {"owner":{"login":"Artmann-Minecraft"},"mirror":true,"name":"ghost-repo"},
                {"owner":{"login":"starred"},"mirror":true,"name":"stranger-repo"}
              ]
              JEOF
              printf 'LarsArtmann/renamed-repo' > "$STUB_HTTP/gh_repos_LarsArtmann_old-name.body"
              printf 'SomeOrg/moved-repo' > "$STUB_HTTP/gh_repos_LarsArtmann_moved-repo.body"
              printf '{"id":5,"mirror":true}' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_old-name.GET.body"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_old-name.GET.code"
              printf 204 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_old-name.DELETE.code"

              run "$RECON"; need_rc recon1 0
              need_has recon1 "rename confirmed (1st pass, will delete next run): LarsArtmann/old-name"
              need_has recon1 "archived: Artmann-Minecraft/ghost-repo"
              need_has recon1 "transferred: LarsArtmann/moved-repo (SomeOrg/moved-repo)"
              need_has recon1 "out-of-scope skipped"
              grep -q '^forgejo_mirror_total 7$' "$TF_R/forgejo_mirror_reconcile.prom" \
                || { echo "FAIL recon1: total 7"; cat "$TF_R/forgejo_mirror_reconcile.prom"; exit 1; }
              grep -q '^forgejo_mirror_org_mirrors 2$' "$TF_R/forgejo_mirror_reconcile.prom" \
                || { echo "FAIL recon1: org_mirrors 2"; exit 1; }
              grep -q '^forgejo_mirror_upstream_deleted_archived 1$' "$TF_R/forgejo_mirror_reconcile.prom" \
                || { echo "FAIL recon1: archived 1"; exit 1; }
              grep -q '^forgejo_mirror_pending_deletes 1$' "$TF_R/forgejo_mirror_reconcile.prom" \
                || { echo "FAIL recon1: pending 1"; exit 1; }
              [ "$(wc -l < "$XDG_STATE_HOME/forgejo-mirror-reconcile/known-stale.txt")" = 3 ] \
                || { echo "FAIL recon1: known-stale flat lines"; cat "$XDG_STATE_HOME/forgejo-mirror-reconcile/known-stale.txt"; exit 1; }
              grep -qxF 'artmann-minecraft/ghost-repo' "$XDG_STATE_HOME/forgejo-mirror-reconcile/known-stale-pairs.txt" \
                || { echo "FAIL recon1: known-stale pairs"; exit 1; }

              run "$RECON"; need_rc recon2 0
              need_has recon2 "healed rename: deleted stale 'LarsArtmann/old-name'"
              grep -q '^forgejo_mirror_pending_deletes 0$' "$TF_R/forgejo_mirror_reconcile.prom" \
                || { echo "FAIL recon2: pending 0"; exit 1; }

              # ============ mirror-health (M07) ============
              TF="$FIX/tf"; mkdir -p "$TF"
              export FORGEJO_MIRROR_HEALTH_TEXTFILE_DIR="$TF"
              export FORGEJO_DB="$FIX/fake.db"; : > "$FORGEJO_DB"
              STALE="$FIX/known-stale.txt"
              export FORGEJO_KNOWN_STALE="$STALE"
              printf 'darkblocks\ndialogueswebinterface\n' > "$STALE"
              export FORGEJO_DEAD_WINDOW=7200
              export FORGEJO_MIRROR_SYNC_INTERVAL=3600

              : > "$FIX/notices"
              export STUB_SQLITE_OUT="$FIX/notices"
              run "$HEALTH"; need_rc health-clean 0
              grep -q '^forgejo_mirror_dead_candidates 0$' "$TF/forgejo_mirror_health.prom" \
                || { echo "FAIL health-clean: prom missing dead_candidates 0"; exit 1; }
              grep -q '^forgejo_mirror_health_flaky_candidates 0$' "$TF/forgejo_mirror_health.prom" \
                || { echo "FAIL health-clean: prom missing flaky_candidates 0"; cat "$TF/forgejo_mirror_health.prom"; exit 1; }

              cat > "$FIX/notices" <<NOTICESEOF
              Failed to update mirror repository '/var/lib/forgejo/data/gitea-repositories/lars/SystemNix.git': fatal: repository not found
              Failed to update mirror repository '/var/lib/forgejo/data/gitea-repositories/lars/SystemNix.git': fatal: repository not found
              Failed to update mirror repository '/var/lib/forgejo/data/gitea-repositories/lars/DarkBlocks.git': fatal: repository not found
              Failed to update mirror repository '/var/lib/forgejo/data/gitea-repositories/lars/DarkBlocks.git': fatal: repository not found
              Failed to update mirror repository wiki '/var/lib/forgejo/data/gitea-repositories/lars/SomeRepo.git.wiki': fatal: repository not found
              Failed to delete repository '/var/lib/forgejo/data/gitea-repositories/lars/Other.git': unrelated notice type text
              NOTICESEOF
              run "$HEALTH"; need_rc health-dead 0; need_has health-dead "dead candidate: SystemNix"
              grep -q '^forgejo_mirror_dead_candidates 1$' "$TF/forgejo_mirror_health.prom" \
                || { echo "FAIL health-dead: expected exactly 1 candidate (2 failed syncs = persistent; DarkBlocks stale-subtracted, wiki+foreign ignored)"; cat "$TF/forgejo_mirror_health.prom"; exit 1; }
              grep -q '^forgejo_mirror_health_flaky_candidates 0$' "$TF/forgejo_mirror_health.prom" \
                || { echo "FAIL health-dead: flaky_candidates must be 0 (DarkBlocks stale-subtracted, nothing transient)"; cat "$TF/forgejo_mirror_health.prom"; exit 1; }
              grep -q '^forgejo_mirror_health_prune_candidates 0$' "$TF/forgejo_mirror_health.prom" \
                || { echo "FAIL health-dead: prune_candidates must be present (0, no prune notices)"; cat "$TF/forgejo_mirror_health.prom"; exit 1; }

              cat > "$FIX/notices" <<NOTICESEOF
              Failed to update mirror repository '/var/lib/forgejo/data/gitea-repositories/lars/SystemNix.git': fatal: unable to access 'https://github.com/LarsArtmann/SystemNix.git/': Could not resolve host: github.com
              NOTICESEOF
              run "$HEALTH"; need_rc health-flaky 0; need_has health-flaky "flaky candidate: SystemNix"
              grep -q '^forgejo_mirror_dead_candidates 0$' "$TF/forgejo_mirror_health.prom" \
                || { echo "FAIL health-flaky: one failed sync in the window must NOT be a dead candidate"; cat "$TF/forgejo_mirror_health.prom"; exit 1; }
              grep -q '^forgejo_mirror_health_flaky_candidates 1$' "$TF/forgejo_mirror_health.prom" \
                || { echo "FAIL health-flaky: expected exactly 1 flaky candidate"; cat "$TF/forgejo_mirror_health.prom"; exit 1; }

              # prune-notice class: parse + known-stale subtraction (the
              # update-notice grep is blind to "Failed to prune ...")
              cat > "$FIX/notices" <<NOTICESEOF
              Failed to prune mirror repository (lars/auto-deduplicate) references: error: could not read Password for 'https://token@github.com': terminal prompts disabled
              Failed to prune mirror repository (lars/DarkBlocks) references: error: could not read Password for 'https://token@github.com': terminal prompts disabled
              Failed to update mirror repository '/var/lib/forgejo/data/gitea-repositories/lars/SystemNix.git': fatal: repository not found
              Failed to update mirror repository '/var/lib/forgejo/data/gitea-repositories/lars/SystemNix.git': fatal: repository not found
              NOTICESEOF
              run "$HEALTH"; need_rc health-prune 0; need_has health-prune "prune candidate: auto-deduplicate"
              grep -q '^forgejo_mirror_health_prune_candidates 1$' "$TF/forgejo_mirror_health.prom" \
                || { echo "FAIL health-prune: expected exactly 1 prune candidate (DarkBlocks stale-subtracted, update-notice ignored)"; cat "$TF/forgejo_mirror_health.prom"; exit 1; }
              grep -q '^forgejo_mirror_dead_candidates 1$' "$TF/forgejo_mirror_health.prom" \
                || { echo "FAIL health-prune: dead_candidates must stay independent (SystemNix)"; cat "$TF/forgejo_mirror_health.prom"; exit 1; }

              export FORGEJO_KNOWN_STALE="$FIX/does-not-exist.txt"
              run "$HEALTH"; need_rc health-nostale 0
              grep -q '^forgejo_mirror_health_scrape_errors 1$' "$TF/forgejo_mirror_health.prom" \
                || { echo "FAIL health-nostale: scrape_errors 1 expected"; exit 1; }
              if grep -q 'forgejo_mirror_dead_candidates' "$TF/forgejo_mirror_health.prom"; then
                echo "FAIL health-nostale: dead_candidates must be ABSENT on scrape error"; exit 1
              fi
              export FORGEJO_KNOWN_STALE="$STALE"

              # ============ census (M08) ============
              unset STUB_SQLITE_OUT
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_user_repos_limit_50_page_1.GET.code"
              cat > "$STUB_HTTP/localhost_3000_api_v1_user_repos_limit_50_page_1.GET.body" <<'CENSUSEOF'
              [
                {"owner":{"login":"lars"},"mirror":true},
                {"owner":{"login":"lars"},"mirror":false},
                {"owner":{"login":"starred"},"mirror":true}
              ]
              CENSUSEOF
              run "$CENSUS"; need_rc census 0
              census_out=$(printf '%s\n' "$capt" | sed -n '/===/,$p' | tail -n +2 | jq -s '.[0]')
              echo "$census_out" | jq -e '.total == 3 and .native == 1 and .mirror == 2' >/dev/null \
                || { echo "FAIL census: wrong counts"; printf '%s\n' "$capt"; exit 1; }
              echo "$census_out" | jq -e '(.per_owner | length) == 2' >/dev/null \
                || { echo "FAIL census: per_owner grouping"; printf '%s\n' "$capt"; exit 1; }

              # ============ avatar-sync (GitHub -> Forgejo, 2026-10-16) ====
              # Fresh counters: this section owns the stub state from here
              # on (earlier sections' asserts already ran). It also re-owns
              # org-listing slots .1/.2 — the mirror section's slot .1 has
              # NO avatar_url (mirror fixtures predate the avatar phase).
              rm -f "$STUB_STATE"/n.* "$STUB_STATE"/req.*
              TF_A="$FIX/tfa"; mkdir -p "$TF_A"
              export FORGEJO_AVATAR_TEXTFILE_DIR="$TF_A"

              # GitHub: user + one org, each with an avatar_url. User bytes
              # DIFFER from forgejo's (upload path); org bytes are already
              # byte-equal (in-sync skip path).
              # DEFAULT IS USER-OFF (owner decision 2026-10-16: OIDC > GitHub
              # for the user avatar), so the upload scenario OPTS IN with
              # FORGEJO_AVATAR_SYNC_USER=true; the default-off behavior is
              # asserted in run 2.
              printf 200 > "$STUB_HTTP/api.github.com_user.GET.code"
              printf '{"login":"LarsArtmann","avatar_url":"https://avatars.githubusercontent.com/u/42?v=4"}' > "$STUB_HTTP/api.github.com_user.GET.body"
              for slot in 1 2; do
                printf 200 > "$STUB_HTTP/$GH_ORGS.$slot.code"
                printf '[{"login":"Artmann-Minecraft","avatar_url":"https://avatars.githubusercontent.com/orgs/Artmann-Minecraft/avatars/avatar-1?v=4"}]' > "$STUB_HTTP/$GH_ORGS.$slot.body"
              done
              printf 200 > "$STUB_HTTP/avatars.githubusercontent.com_u_42_v_4.GET.code"
              printf 'USER-BYTES' > "$STUB_HTTP/avatars.githubusercontent.com_u_42_v_4.GET.body"
              printf 200 > "$STUB_HTTP/avatars.githubusercontent.com_orgs_Artmann-Minecraft_avatars_avatar-1_v_4.GET.code"
              printf 'ORG-BYTES' > "$STUB_HTTP/avatars.githubusercontent.com_orgs_Artmann-Minecraft_avatars_avatar-1_v_4.GET.body"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_user.GET.code"
              printf '{"id":1,"avatar_url":"http://localhost:3000/avatars/u-old"}' > "$STUB_HTTP/localhost_3000_api_v1_user.GET.body"
              printf 200 > "$STUB_HTTP/localhost_3000_avatars_u-old.GET.code"
              printf 'old-user-bytes' > "$STUB_HTTP/localhost_3000_avatars_u-old.GET.body"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_orgs_Artmann-Minecraft.GET.code"
              printf '{"id":7,"avatar_url":"http://localhost:3000/avatars/o-current"}' > "$STUB_HTTP/localhost_3000_api_v1_orgs_Artmann-Minecraft.GET.body"
              printf 200 > "$STUB_HTTP/localhost_3000_avatars_o-current.GET.code"
              printf 'ORG-BYTES' > "$STUB_HTTP/localhost_3000_avatars_o-current.GET.body"
              printf 204 > "$STUB_HTTP/localhost_3000_api_v1_user_avatar.POST.code"
              : > "$STUB_HTTP/localhost_3000_api_v1_user_avatar.POST.body"

              # Run 1 (user OPTED IN): user upload + org in-sync
              export FORGEJO_AVATAR_SYNC_USER=true
              run "$AVATAR"; need_rc avatar-happy 0
              need_has avatar-happy "user:LarsArtmann: avatar updated"
              need_has avatar-happy "targets=2 updated=1 in-sync=1 failed=0"
              # POST payload contract (swagger v15.0.10: {"image": base64})
              grep -q '"image"' "$STUB_STATE/req.localhost_3000_api_v1_user_avatar.POST.1.json" \
                || { echo "FAIL avatar: POST payload lacks image"; cat "$STUB_STATE/req.localhost_3000_api_v1_user_avatar.POST.1.json"; exit 1; }
              [ "$(jq -r .image "$STUB_STATE/req.localhost_3000_api_v1_user_avatar.POST.1.json" | base64 -d)" = "USER-BYTES" ] \
                || { echo "FAIL avatar: POST image is not the GitHub bytes round-trip"; exit 1; }
              grep -q '^forgejo_avatar_uploaded 1$' "$TF_A/forgejo_avatar_sync.prom" \
                || { echo "FAIL avatar: metrics uploaded"; cat "$TF_A/forgejo_avatar_sync.prom"; exit 1; }
              grep -q '^forgejo_avatar_in_sync 1$' "$TF_A/forgejo_avatar_sync.prom" \
                || { echo "FAIL avatar: metrics in_sync"; exit 1; }

              # Run 2 = the DEFAULT (env unset): org converges, the user
              # avatar is NOT posted (OIDC owns it by default).
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_orgs_Artmann-Minecraft.GET.2.code"
              printf '{"id":7,"avatar_url":"http://localhost:3000/avatars/o-current"}' > "$STUB_HTTP/localhost_3000_api_v1_orgs_Artmann-Minecraft.GET.2.body"
              unset FORGEJO_AVATAR_SYNC_USER
              run "$AVATAR"; need_rc avatar-converged 0
              need_has avatar-converged "User avatar sync skipped"
              need_has avatar-converged "targets=1 updated=0 in-sync=1 failed=0"
              [ "$(ls "$STUB_STATE" | grep -c 'req.localhost_3000_api_v1_user_avatar.POST')" = 1 ] \
                || { echo "FAIL avatar: user avatar POSTed despite default-off"; exit 1; }

              # POST failure: warn + counted, exit AFTER the full pass
              rm -f "$STUB_STATE"/n.*
              printf 500 > "$STUB_HTTP/localhost_3000_api_v1_user_avatar.POST.code"
              export FORGEJO_AVATAR_SYNC_USER=true
              run "$AVATAR"; need_rc avatar-postfail 1
              need_has avatar-postfail "user:LarsArtmann: avatar POST failed (HTTP 500) — retried next run"
              need_has avatar-postfail "targets=2 updated=0 in-sync=1 failed=1"
              grep -q '^forgejo_avatar_failed 1$' "$TF_A/forgejo_avatar_sync.prom" \
                || { echo "FAIL avatar: metrics failed"; cat "$TF_A/forgejo_avatar_sync.prom"; exit 1; }
              unset FORGEJO_AVATAR_SYNC_USER

              # ---- forgejo-release-shadow (release shadow M-plan)
              # FORGEJO_URL pinned to the fixture's localhost:3000.
              export FORGEJO_URL=http://localhost:3000
              FJ_TAG_KEY="localhost_3000_api_v1_repos_lars_dnsblockd_releases_tags_v1.0.0"
              GH_TAG_KEY="api.github.com_repos_LarsArtmann_dnsblockd_releases_tags_v1.0.0"
              GH_CREATE_KEY="api.github.com_repos_LarsArtmann_dnsblockd_releases"
              ASSET_KEY="localhost_asset1"
              # Upload URL carries ?name=asset1; the stub sanitizer maps
              # the whole URL to this key.
              UPLOAD_KEY="localhost_upload_name_asset1"
              REL_BODY='{"tag_name":"v1.0.0","name":"v1.0.0","body":"notes","assets":[{"browser_download_url":"http://localhost/asset1"}]}'

              # Skip-when-disabled: empty GITHUB_TOKEN exits 0 without
              # touching any API (the stub would 404 everything).
              GITHUB_TOKEN= FORGEJO_TOKEN=fxtok FORGEJO_REPO=dnsblockd \
                GITHUB_OWNER=LarsArtmann GITHUB_REPO=dnsblockd \
                FORGEJO_TAG=v1.0.0 run "$SHADOW"
              need_rc shadow-skip 0
              need_has shadow-skip "shadow disabled, skipping"

              # Happy path: forgejo release found (FORGEJO_TAG given),
              # github tag absent (stub default 404, probe has no -f),
              # release created (201 + upload_url), asset downloaded
              # (200) and uploaded (201).
              printf '200' > "$STUB_HTTP/''${FJ_TAG_KEY}.GET.code"
              printf '%s' "$REL_BODY" > "$STUB_HTTP/''${FJ_TAG_KEY}.GET.body"
              printf '200' > "$STUB_HTTP/''${GH_CREATE_KEY}.POST.code"
              printf '{"upload_url":"http://localhost/upload{?name}"}' > "$STUB_HTTP/''${GH_CREATE_KEY}.POST.body"
              printf '200' > "$STUB_HTTP/''${ASSET_KEY}.GET.code"
              printf 'binary-blob' > "$STUB_HTTP/''${ASSET_KEY}.GET.body"
              printf '201' > "$STUB_HTTP/''${UPLOAD_KEY}.POST.code"
              FORGEJO_TOKEN=fxtok FORGEJO_REPO=dnsblockd \
                GITHUB_TOKEN=gxtok GITHUB_OWNER=LarsArtmann GITHUB_REPO=dnsblockd \
                FORGEJO_TAG=v1.0.0 run "$SHADOW"
              need_rc shadow-happy 0
              need_has shadow-happy "1/1 assets mirrored"
              grep -qF 'tag_name' "$STUB_STATE/req.''${GH_CREATE_KEY}.POST.1.json" \
                || { echo "FAIL shadow: release POST payload"; exit 1; }

              # Already-mirrored: github tag exists with >= forgejo
              # assets (2 vs 1) — idempotent no-op.
              printf '200' > "$STUB_HTTP/''${GH_TAG_KEY}.GET.code"
              printf '{"assets":[{},{}]}' > "$STUB_HTTP/''${GH_TAG_KEY}.GET.body"
              FORGEJO_TOKEN=fxtok FORGEJO_REPO=dnsblockd \
                GITHUB_TOKEN=gxtok GITHUB_OWNER=LarsArtmann GITHUB_REPO=dnsblockd \
                FORGEJO_TAG=v1.0.0 run "$SHADOW"
              need_rc shadow-idem 0
              need_has shadow-idem "already mirrored"

              # Deficient shadow: github has FEWER assets (0) than
              # forgejo (1) — refuse loudly, never silently append.
              printf '{"assets":[]}' > "$STUB_HTTP/''${GH_TAG_KEY}.GET.body"
              FORGEJO_TOKEN=fxtok FORGEJO_REPO=dnsblockd \
                GITHUB_TOKEN=gxtok GITHUB_OWNER=LarsArtmann GITHUB_REPO=dnsblockd \
                FORGEJO_TAG=v1.0.0 run "$SHADOW"
              need_rc shadow-deficient 1
              need_has shadow-deficient "heal manually"

              # Missing FORGEJO_TAG and no forgejo latest release (the
              # latest probe 404s by stub default, curl -f aborts) —
              # loud failure, not a silent skip.
              FORGEJO_TOKEN=fxtok FORGEJO_REPO=dnsblockd \
                GITHUB_TOKEN=gxtok GITHUB_OWNER=LarsArtmann GITHUB_REPO=dnsblockd \
                run "$SHADOW"
              need_rc shadow-notag 1

              # ---- forgejo-branch-protect (T22)
              # Happy: repo native, default branch unprotected -> POST.
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_prot-happy.GET.1.code"
              printf '{"default_branch":"master","mirror":false}' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_prot-happy.GET.1.body"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_prot-happy_branch_protections.GET.1.code"
              printf '[]' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_prot-happy_branch_protections.GET.1.body"
              printf 201 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_prot-happy_branch_protections.POST.1.code"
              FORGEJO_TOKEN=fxtok FORGEJO_URL=http://localhost:3000 \
                FORGEJO_CANONICAL_REPOS=prot-happy run "$PROTECT"
              need_rc prot-happy 0
              need_has prot-happy "master protected"
              jq -e '.rule_name == "master" and .enable_push == true' \
                "$STUB_STATE/req.localhost_3000_api_v1_repos_lars_prot-happy_branch_protections.POST.1.json" > /dev/null \
                || { echo "FAIL branch-protect: POST payload"; exit 1; }

              # Idempotent: protection already present -> skip, no POST.
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_prot-idem.GET.1.code"
              printf '{"default_branch":"main","mirror":false}' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_prot-idem.GET.1.body"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_prot-idem_branch_protections.GET.1.code"
              printf '[{"rule_name":"main"}]' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_prot-idem_branch_protections.GET.1.body"
              FORGEJO_TOKEN=fxtok FORGEJO_URL=http://localhost:3000 \
                FORGEJO_CANONICAL_REPOS=prot-idem run "$PROTECT"
              need_rc prot-idem 0
              need_has prot-idem "already protected"
              [ ! -f "$STUB_STATE/req.localhost_3000_api_v1_repos_lars_prot-idem_branch_protections.POST.1.json" ] \
                || { echo "FAIL branch-protect: idem must not POST"; exit 1; }

              # Refuse mirrors (protection is for primaries).
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_prot-mirror.GET.1.code"
              printf '{"default_branch":"master","mirror":true}' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_prot-mirror.GET.1.body"
              FORGEJO_TOKEN=fxtok FORGEJO_URL=http://localhost:3000 \
                FORGEJO_CANONICAL_REPOS=prot-mirror run "$PROTECT"
              need_rc prot-mirror 1
              need_has prot-mirror "flip first"

              # Empty canonicalRepos -> quiet no-op.
              FORGEJO_TOKEN=fxtok FORGEJO_CANONICAL_REPOS= run "$PROTECT"
              need_rc prot-empty 0

              # ============ post-flip verify (fleet-cutover M3) ============
              # Happy path: all five checks green, exit 0.
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-happy.GET.code"
              printf '{"mirror":false,"has_actions":true,"default_branch":"master"}' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-happy.GET.body"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-happy_contents_.forgejo_workflows.GET.code"
              printf '[{"name":"ci.yml"},{"name":"release.yml"}]' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-happy_contents_.forgejo_workflows.GET.body"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-happy_push_mirrors.GET.code"
              printf '[{"id":1}]' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-happy_push_mirrors.GET.body"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-happy_branch_protections.GET.code"
              printf '[{"rule_name":"master"}]' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-happy_branch_protections.GET.body"
              run "$VERIFY" pv-happy; need_rc pv-happy 0
              need_has pv-happy "failures=0"

              # Still a pull mirror -> native check fails loudly.
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-mirror.GET.code"
              printf '{"mirror":true,"has_actions":true,"default_branch":"master"}' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-mirror.GET.body"
              run "$VERIFY" pv-mirror; need_rc pv-mirror 1
              need_has pv-mirror "still a PULL mirror"

              # Actions off: refuse without the flag, PATCH with it.
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-actions.GET.code"
              printf '{"mirror":false,"has_actions":false,"default_branch":"master"}' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-actions.GET.body"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-actions_contents_.forgejo_workflows.GET.code"
              printf '[{"name":"ci.yml"},{"name":"release.yml"}]' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-actions_contents_.forgejo_workflows.GET.body"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-actions_push_mirrors.GET.code"
              printf '[{"id":2}]' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-actions_push_mirrors.GET.body"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-actions_branch_protections.GET.code"
              printf '[{"rule_name":"master"}]' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-actions_branch_protections.GET.body"
              run "$VERIFY" pv-actions; need_rc pv-actions 1
              need_has pv-actions "re-run with"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-actions.PATCH.code"
              run "$VERIFY" pv-actions --patch-actions; need_rc pv-actions-patch 0
              # Parse the PATCH payload, don't grep it (M-lesson).
              jq -e '.has_actions == true' \
                "$STUB_STATE/req.localhost_3000_api_v1_repos_lars_pv-actions.PATCH.1.json" > /dev/null \
                || { echo "FAIL pv-actions: PATCH payload"; exit 1; }

              # Workflows missing (non-array listing) -> workflows check fails.
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-wf.GET.code"
              printf '{"mirror":false,"has_actions":true,"default_branch":"master"}' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-wf.GET.body"
              printf 404 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-wf_contents_.forgejo_workflows.GET.code"
              printf '{"message":"Not Found"}' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-wf_contents_.forgejo_workflows.GET.body"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-wf_push_mirrors.GET.code"
              printf '[{"id":3}]' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-wf_push_mirrors.GET.body"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-wf_branch_protections.GET.code"
              printf '[{"rule_name":"master"}]' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-wf_branch_protections.GET.body"
              run "$VERIFY" pv-wf; need_rc pv-wf 1
              need_has pv-wf "workflows"

              # No push mirror attached -> mirror check fails with a fix hint.
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-nomirror.GET.code"
              printf '{"mirror":false,"has_actions":true,"default_branch":"main"}' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-nomirror.GET.body"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-nomirror_contents_.forgejo_workflows.GET.code"
              printf '[{"name":"ci.yml"},{"name":"release.yml"}]' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-nomirror_contents_.forgejo_workflows.GET.body"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-nomirror_push_mirrors.GET.code"
              printf '[]' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-nomirror_push_mirrors.GET.body"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-nomirror_branch_protections.GET.code"
              printf '[{"rule_name":"main"}]' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-nomirror_branch_protections.GET.body"
              run "$VERIFY" pv-nomirror; need_rc pv-nomirror 1
              need_has pv-nomirror "push mirror attached"

              # Unprotected default branch -> protection check fails.
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-noprot.GET.code"
              printf '{"mirror":false,"has_actions":true,"default_branch":"main"}' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-noprot.GET.body"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-noprot_contents_.forgejo_workflows.GET.code"
              printf '[{"name":"ci.yml"},{"name":"release.yml"}]' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-noprot_contents_.forgejo_workflows.GET.body"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-noprot_push_mirrors.GET.code"
              printf '[{"id":4}]' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-noprot_push_mirrors.GET.body"
              printf 200 > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-noprot_branch_protections.GET.code"
              printf '[]' > "$STUB_HTTP/localhost_3000_api_v1_repos_lars_pv-noprot_branch_protections.GET.body"
              run "$VERIFY" pv-noprot; need_rc pv-noprot 1
              need_has pv-noprot "branch protection (main)"

              echo "PASS: all forgejo staged-primary script fixtures" > "$out"
            '';

        # Fixture test for scripts/migrate-forgejo-subvol.sh guard
        # branches (plan M02 debt): the REAL script against stubbed
        # btrfs/systemctl/chown (plain bash script — PATH stubs work
        # directly) with env-overridden state/subvol dirs and REAL
        # rsync/checksum verification.
        migrate-forgejo-subvol-fixture =
          pkgs.runCommand "migrate-forgejo-subvol-fixture"
            {
              nativeBuildInputs = with pkgs; [
                bash
                rsync
                gawk
                coreutils
                gnused
                findutils
                gnugrep
                diffutils
              ];
            }
            ''
              set -euo pipefail
              FIX=$(mktemp -d)
              STUB_BIN="$FIX/stub-bin"; mkdir -p "$STUB_BIN"

              cat > "$STUB_BIN/btrfs" <<'STUBEOF'
              #!${pkgs.bash}/bin/bash
              # btrfs subvolume <show|create> <path>: path is $3
              cmd="''${1:-}/''${2:-}"; path="''${3:-}"
              case "$cmd" in
                subvolume/show) [ -f "$path.created" ] && exit 0; exit 1 ;;
                subvolume/create) mkdir -p "$path" && touch "$path.created"; exit 0 ;;
              esac
              exit 1
              STUBEOF
              chmod +x "$STUB_BIN/btrfs"

              cat > "$STUB_BIN/systemctl" <<'STUBEOF'
              #!${pkgs.bash}/bin/bash
              # is-active --quiet <unit>: mnt-hot.mount active unless
              # STUB_MOUNT_DOWN=1; family units active iff
              # STUB_FAMILY_ACTIVE=1; everything else inactive.
              if [ "''${1:-}" = "is-active" ]; then
                unit="''${3:-}"
                if [ "$unit" = "mnt-hot.mount" ]; then
                  [ "''${STUB_MOUNT_DOWN:-0}" = 1 ] && exit 3
                  exit 0
                fi
                case "$unit" in
                  forgejo*) [ "''${STUB_FAMILY_ACTIVE:-0}" = 1 ] && exit 0; exit 3 ;;
                esac
                exit 3
              fi
              exit 0
              STUBEOF
              chmod +x "$STUB_BIN/systemctl"

              printf '#!${pkgs.bash}/bin/bash\nexit 0\n' > "$STUB_BIN/chown"
              chmod +x "$STUB_BIN/chown"

              cat > "$STUB_BIN/findmnt" <<'STUBEOF'
              #!${pkgs.bash}/bin/bash
              # findmnt -n -o SOURCE --mountpoint <path>: mountpoint
              # iff STUB_STATE_MOUNTED=1 (the flip-deploy-live state).
              if [ "''${STUB_STATE_MOUNTED:-0}" = 1 ]; then
                echo "/dev/stub-nvme0n1p2[/hot/forgejo]"
                exit 0
              fi
              exit 1
              STUBEOF
              chmod +x "$STUB_BIN/findmnt"

              export PATH="$STUB_BIN:$PATH"
              SCRIPT=${root}/scripts/migrate-forgejo-subvol.sh
              rc=0; capt=""
              # NOTE: capture var is `capt` — `out` is RESERVED (the
              # derivation output path); shadowing it made the final
              # `echo PASS > "$out"` redirect into a garbage filename.
              run() { capt=$(env MIGRATE_FORGEJO_STATE_DIR="$STATE" MIGRATE_FORGEJO_SUBVOL="$SUBVOL" bash "$SCRIPT" "$@" 2>&1) && rc=0 || rc=$?; }
              need_rc() { [ "$rc" = "$2" ] || { echo "FAIL $1: rc=$rc want $2"; printf '%s\n' "$capt"; exit 1; }; }
              need_has() { printf '%s\n' "$capt" | grep -qF "$2" || { echo "FAIL $1: missing text: $2"; printf '%s\n' "$capt"; exit 1; }; }

              fresh() {
                ROOT="$FIX/''${1:-case}"
                rm -rf "$ROOT"
                STATE="$ROOT/var-lib-forgejo"
                SUBVOL="$ROOT/mnt-hot-hot-forgejo"
                mkdir -p "$STATE/data" "$SUBVOL"
                for i in $(seq 1 30); do
                  printf 'content-%s\n' "$i" > "$STATE/data/file-$i"
                done
              }

              # 1. mount down -> prepare refuses
              fresh mountdown
              export STUB_MOUNT_DOWN=1
              run prepare; need_rc mountdown 1; need_has mountdown "not mounted"
              unset STUB_MOUNT_DOWN

              # 2. prepare happy + idempotent
              fresh prep
              run prepare; need_rc prep 0; need_has prep "prepare done"
              run prepare; need_rc prep2 0; need_has prep2 "subvol already exists"

              # 2b. flip-deploy-live state (2026-10-02 class): STATE_DIR
              # is the mounted EMPTY subvol, real data shadowed -> prepare
              # refuses with the umount repair, never rsyncs the mount.
              fresh shadowed
              export STUB_STATE_MOUNTED=1
              run prepare; need_rc shadowed 1; need_has shadowed "MOUNTPOINT"
              printf '%s\n' "$capt" | grep -qF "umount $STATE" || { echo "FAIL shadowed: umount repair missing"; exit 1; }
              [ ! -e "$SUBVOL/data" ] || { echo "FAIL shadowed: rsync ran against the mount"; exit 1; }
              unset STUB_STATE_MOUNTED

              # 2c. already migrated (marker present + mounted) -> refuse
              fresh done
              touch "$SUBVOL/.subvol-migrated"
              export STUB_STATE_MOUNTED=1
              run prepare; need_rc done 1; need_has done "ALREADY COMPLETED"
              unset STUB_STATE_MOUNTED
              rm -f "$SUBVOL/.subvol-migrated"

              # 3. finalize without prepare (empty subvol) refuses
              fresh noprep
              run finalize; need_rc noprep 1; need_has noprep "run" # mentions prepare requirement
              printf '%s\n' "$capt" | grep -qi "prepare" || { echo "FAIL noprep: message lacks prepare hint"; exit 1; }

              # 4. finalize with family active refuses
              fresh fam
              run prepare >/dev/null
              export STUB_FAMILY_ACTIVE=1
              run finalize; need_rc fam 1; need_has fam "still active"
              unset STUB_FAMILY_ACTIVE

              # 5. dry-run: plan only, no swap
              fresh dry
              run prepare >/dev/null
              run finalize --dry-run; need_rc dry 0; need_has dry "DRY RUN"
              [ -d "$STATE/data" ] || { echo "FAIL dry: state mutated"; exit 1; }
              [ ! -e "$STATE.qlc-pre-subvol" ] || { echo "FAIL dry: safety copy created"; exit 1; }

              # 6. happy finalize: verify + swap
              fresh fin
              run prepare >/dev/null
              run finalize; need_rc fin 0; need_has fin "finalize DONE"
              [ -d "$STATE.qlc-pre-subvol/data" ] || { echo "FAIL fin: safety copy missing"; exit 1; }
              [ -d "$STATE" ] || { echo "FAIL fin: new mountpoint missing"; exit 1; }
              [ -z "$(ls -A "$STATE")" ] || { echo "FAIL fin: mountpoint not empty"; exit 1; }
              [ -f "$SUBVOL/.subvol-migrated" ] || { echo "FAIL fin: migration marker missing in subvol"; exit 1; }
              diff -r --exclude=.subvol-migrated "$STATE.qlc-pre-subvol" "$SUBVOL" >/dev/null || { echo "FAIL fin: safety copy != subvol"; exit 1; }

              # 7. verification guard: tamper the destination with
              # IDENTICAL size and mtime so rsync's quick-check SKIPS
              # the file — the sampled checksum must then catch it and
              # refuse the swap (a plain tamper would just be healed by
              # the delta rsync before verification runs).
              fresh corrupt
              run prepare >/dev/null
              printf 'content-X\n' > "$SUBVOL/data/file-1"
              touch -r "$STATE/data/file-1" "$SUBVOL/data/file-1"
              run finalize; need_rc corrupt 1; need_has corrupt "checksum mismatch"
              [ -d "$STATE/data" ] || { echo "FAIL corrupt: source was moved despite mismatch"; exit 1; }
              [ ! -e "$STATE.qlc-pre-subvol" ] || { echo "FAIL corrupt: swapped despite mismatch"; exit 1; }

              echo "PASS: migrate-forgejo-subvol guard branches" > "$out"
            '';

        # Label-semantics drift pin (services.md row, carried since the
        # 2026-10-11 05-37 postmortem; the 03:46 false-premise class).
        # Eval-time (asserts fire under `nix flake check --no-build`, the
        # pre-commit path): parses runnerLabels out of forgejo.nix instead
        # of trusting it — exact-string workflow matching on the declared
        # NAME is load-bearing for every CI job (`runs-on: native`), and
        # the contract comment is the only in-repo documentation of why
        # the workflow side must NOT carry the schema. Deliberate drift =
        # update this check in the same commit. Regex note: Nix's
        # std::regex extended grammar rejects backslash-escaped brackets
        # (`\]` is invalid) — the closing bracket uses the POSIX []]
        # class form and paren-bearing markers avoid escapes entirely.
        forgejo-label-semantics-selftest =
          let
            moduleText = builtins.readFile (root + "/modules/nixos/services/forgejo.nix");
            scriptsText = builtins.readFile (root + "/modules/nixos/services/_forgejo-scripts.nix");
            labelBlock =
              let
                m = builtins.match ".*runnerLabels = \\[([^;]*)[]];.*" moduleText;
              in
              assert
                m != null
                || throw "forgejo-label-semantics-selftest: runnerLabels block missing or garbled in modules/nixos/services/forgejo.nix";
              builtins.head m;
            # Every label in its order (comment lines dropped): the set is
            # pinned here, so a label added or moved is a loud check edit,
            # never a silent config edit.
            labels =
              map
                (
                  line:
                  let
                    m = builtins.match "[[:space:]]*\"([A-Za-z0-9._:/-]+)\"[[:space:]]*" line;
                  in
                  assert
                    m != null
                    || throw "forgejo-label-semantics-selftest: runnerLabels holds a line that is not one quoted label ('${line}') — the v13 daemon declares label NAMES only and workflows match exact-string; edit this check in the same commit";
                  builtins.head m
                )
                (
                  builtins.filter (line: builtins.match "[[:space:]]*(#.*)?" line == null) (
                    lib.splitString "\n" labelBlock
                  )
                );
            label = builtins.head labels;
            nameSchema =
              let
                m = builtins.match "([A-Za-z0-9._-]+):([A-Za-z0-9._/-]+)" label;
              in
              assert m != null || throw "forgejo-label-semantics-selftest: label '${label}' is not name:schema";
              m;
            contractPresent =
              marker: comment:
              assert
                builtins.match ".*${marker}.*" moduleText != null
                || throw "forgejo-label-semantics-selftest: contract marker '${comment}' vanished from forgejo.nix — restore the name:schema comment (declared NAMES, workflows match exact-string, never 'native:host' in runs-on)";
              true;
          in
          assert
            labels == [
              "native:host"
              "ubuntu-latest:host"
              "evo-x2:host"
            ]
            || throw "forgejo-label-semantics-selftest: runnerLabels drifted from native:host, ubuntu-latest:host, evo-x2:host to \"${lib.concatStringsSep ", " labels}\" — every workflow's runs-on must be updated in lockstep (docs/services/broadwell.md, \"The runner\"); update this check in the same commit";
          assert
            builtins.all (label: lib.hasSuffix ":host" label) labels
            || throw "forgejo-label-semantics-selftest: a label is not in host mode — only host-mode is wired (Docker labels removed 2026-10-08)";
          assert
            builtins.match ".*runner.fetch_interval = \"15s\";.*" moduleText != null
            || throw "forgejo-label-semantics-selftest: evo-x2's runner no longer polls every 15 s — the laptop's runner takes a job on a shared label only while this one polls slower (docs/services/broadwell.md, \"The runner\")";
          assert
            builtins.head nameSchema == "native"
            || throw "forgejo-label-semantics-selftest: declared label NAME changed to '${builtins.head nameSchema}' — every workflow's runs-on must be updated in lockstep";
          assert
            builtins.elemAt nameSchema 1 == "host"
            || throw "forgejo-label-semantics-selftest: label schema changed to '${builtins.elemAt nameSchema 1}' — only host-mode is wired (Docker labels removed 2026-10-08)";
          assert contractPresent "name:schema" "name:schema contract comment";
          assert contractPresent "runs-on: native" "runs-on: native workflow guidance";
          assert contractPresent "daemon.go Declare" "v13 Declare source-verify marker";
          assert
            builtins.match ".*runner.labels = runnerLabels;.*" moduleText != null
            || throw "forgejo-label-semantics-selftest: config runner.labels no longer sourced from runnerLabels — DefaultLabels (connections without labels) would declare nothing";
          assert
            builtins.match ".*--labels .*runnerLabels.*" scriptsText != null
            || throw "forgejo-label-semantics-selftest: legacy register no longer passes runnerLabels (v13-deprecated but still the provisioning path)";
          assert
            builtins.match ".*\"native:host\".*" scriptsText == null
            || throw "forgejo-label-semantics-selftest: hardcoded label literal appeared in _forgejo-scripts.nix — labels must flow from the single runnerLabels binding";
          pkgs.runCommand "forgejo-label-semantics-selftest" { } ''
            echo "PASS: forgejo label semantics pinned (native:host, ubuntu-latest:host, evo-x2:host, 15 s fetch interval, name:schema contract, single-source wiring)" > "$out"
          '';

      };
    };
}
