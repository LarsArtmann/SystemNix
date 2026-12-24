#!/usr/bin/env bash
# pim-sync consent launcher (runbook: docs/services/pim-sync.md).
#
# Does the agent half of the pim-sync go-live in one run: it ingests the GCP
# Desktop client JSON into sops, drives the Google consents (the owner only
# clicks Continue in the browser that opens) and ingests the four token files
# into sops. No secret value reaches a command line, a history file or
# stdout: values travel file -> sops, then sops -> a 0600 file on tmpfs.
#
# The host age identity is derived into a shell variable and handed to sops
# through its environment as the INVOKING user. sops never runs behind sudo:
# sudo journals the full COMMAND line, so `sudo env SOPS_AGE_KEY=... sops`
# writes the identity into the system journal (7 such lines, 2026-11-22 and
# 2026-11-25).
#
# Every sops value must stay ONE string (sops-nix renders string values
# only, any other type fails the whole activation), and the sops CLI cannot
# write a JSON document as one: `sops set --value-file` / `--value-stdin`
# parse the string a second time and store an object (sops 3.13.3, proven
# on a scratch copy 2026-11-28). The ingest therefore decrypts the file to
# tmpfs, edits it as data and encrypts it again, and replaces the file only
# when every untouched value, every written value and the recipient set are
# proven identical.
#
# --reseed is the step AFTER the deploy that rendered fresh seeds. The sync
# seeds a token only into an EMPTY slot (upstream module: once state holds a
# token, state owns it), so a host that already ran keeps its dead runtime
# copies through every deploy (2026-12-07: four expired tokens sat there
# byte-identical to their seeds' predecessors).
#
# --from-sops restores the runtime copies straight from the sops file, for the
# host whose grants died BEFORE a deploy rendered the fresh seeds (the deploy
# gates can stay shut for hours while the sync is down; 2026-12-22 to 24).
# --reseed refuses that host's stale seed by design, so this is the step that
# needs no deploy. The bytes are the ones the deploy renders, but --reseed is
# NOT its follow-up: from its first refresh on the sync owns the runtime copy
# (it rewrites the file), and --reseed would write the consent-time token back
# over it.
#
# A stored token does not say which Google account granted it, so every
# grant is checked against Google BEFORE it is stored (verify_grant below)
# and the consent URL carries login_hint for the intended account.
set -euo pipefail

die() {
  echo "pim-sync-consent: $*" >&2
  exit 1
}

usage() {
  cat <<'USAGE'
usage: pim-sync-consent.sh [--client-json <file>] [--account personal|work] [--secret-file <file>] [--no-browser] [--pim-sync <bin>]
       pim-sync-consent.sh --reseed
       pim-sync-consent.sh --from-sops

  --client-json <file>  validate this GCP Desktop client JSON and ingest it into sops first
  --account <name>      only this account's two grants (default: personal and work)
  --secret-file <file>  read the client JSON from this file instead of sops
  --no-browser          print each consent URL instead of opening it
  --pim-sync <bin>      pim-sync binary (default: the flake input's package)
  --reseed              copy the four rendered token seeds over the runtime token
                        copies; run it after the deploy that rendered them
  --from-sops           copy the four tokens the sops file holds over the runtime
                        copies; the step before that deploy, when the sync is down

PIM_SYNC_SOPS_FILE overrides the sops file (test runs against a scratch copy);
PIM_SYNC_CONSENT_TIMEOUT bounds each consent in seconds (default 600);
PIM_SYNC_SEED_DIR and PIM_SYNC_TOKENS_DIR override the two token directories
(default /var/lib/pim-sync-seed and /var/lib/pim-sync/tokens; test runs only).

Every consent needs a browser ON THIS HOST (the redirect goes to its loopback
interface). personal = lartyhd@gmail.com, work = lars@helpless.ai.
USAGE
}

client_json=
account=
secret_file=
no_browser=false
pim_sync_bin=
reseed=false
from_sops=false
seed_dir=${PIM_SYNC_SEED_DIR:-/var/lib/pim-sync-seed}
tokens_dir=${PIM_SYNC_TOKENS_DIR:-/var/lib/pim-sync/tokens}
consent_timeout=${PIM_SYNC_CONSENT_TIMEOUT:-600}
sops_file=${PIM_SYNC_SOPS_FILE:-platforms/nixos/secrets/pim-sync.yaml}
sops_rule_path=platforms/nixos/secrets/pim-sync.yaml
browser_units=0

while [ "$#" -gt 0 ]; do
  case $1 in
  --client-json)
    [ "$#" -ge 2 ] || die "--client-json needs a file"
    client_json=$2
    shift 2
    ;;
  --account)
    [ "$#" -ge 2 ] || die "--account needs a name"
    account=$2
    shift 2
    ;;
  --secret-file)
    [ "$#" -ge 2 ] || die "--secret-file needs a file"
    secret_file=$2
    shift 2
    ;;
  --no-browser)
    no_browser=true
    shift
    ;;
  --pim-sync)
    [ "$#" -ge 2 ] || die "--pim-sync needs a path"
    pim_sync_bin=$2
    shift 2
    ;;
  --reseed)
    reseed=true
    shift
    ;;
  --from-sops)
    from_sops=true
    shift
    ;;
  -h | --help)
    usage
    exit 0
    ;;
  *)
    usage >&2
    die "unknown argument: $1"
    ;;
  esac
done

declare -A account_email=(
  ["personal"]=lartyhd@gmail.com
  ["work"]=lars@helpless.ai
)
declare -A token_key=(
  ["personal.json"]=pim_sync_token_personal
  ["work.json"]=pim_sync_token_work
  ["personal-calendar.json"]=pim_sync_token_personal_calendar
  ["work-calendar.json"]=pim_sync_token_work_calendar
)

if [ -n "$account" ]; then
  accounts=("$account")
else
  accounts=(personal work)
fi
for name in "${accounts[@]}"; do
  [ -n "${account_email[$name]:-}" ] || die "unknown account '$name' (personal or work)"
done

if $from_sops && $reseed; then
  die "one of --reseed or --from-sops: the first copies the rendered seeds, the second the sops file"
fi
if $reseed || $from_sops; then
  if [ -n "$account$client_json$secret_file$pim_sync_bin" ] || $no_browser; then
    if $reseed; then
      die "--reseed copies token files and takes none of the consent flags"
    fi
    die "--from-sops copies token files and takes none of the consent flags"
  fi
fi

[ -n "${XDG_RUNTIME_DIR:-}" ] || die "XDG_RUNTIME_DIR is unset: no tmpfs for the plaintext work dir"
work=$XDG_RUNTIME_DIR/pim-sync-consent.$$
auth_pid=

# rm, not trash, for this one directory: it lives on tmpfs and holds
# plaintext secrets, and trash would copy them onto the disk.
cleanup() {
  if [ -n "$auth_pid" ]; then
    kill "$auth_pid" 2>/dev/null || true
  fi
  [ -z "${work:-}" ] || rm -rf -- "$work"
}
trap cleanup EXIT

command -v jq >/dev/null || die "jq is not on PATH"
command -v curl >/dev/null || die "curl is not on PATH"

mkdir -m 700 "$work"
mkdir -m 700 "$work/tokens"
: >"$work/written.tsv"

need_sops() {
  if [ -n "${SOPS_AGE_KEY:-}" ]; then
    return
  fi
  for tool in sops ssh-to-age sudo; do
    command -v "$tool" >/dev/null || die "$tool is not on PATH"
  done
  sudo -n true 2>/dev/null || die "passwordless sudo is required to derive the age identity from the host key"
  [ -w "$sops_file" ] || die "$sops_file is not writable by $(id -un)"
  SOPS_AGE_KEY=$(sudo -n cat /etc/ssh/ssh_host_ed25519_key | ssh-to-age -private-key) ||
    die "cannot derive the age identity from the host key"
  export SOPS_AGE_KEY
}

value_sha() { # <json file> <key>: sha256 of the key's string value, exact bytes
  jq -j --arg key "$2" '.[$key]' "$1" | sha256sum | cut -d' ' -f1
}

# Public shape of the sops metadata that a rewrite must not change.
sops_shape() {
  sed -n '/^sops:/,$p' "$1" | grep -E 'recipient: age1|unencrypted_suffix|shamir_threshold' | sort
}

# Writes string values (key <TAB> file pairs in $work/written.tsv) into the
# sops file and proves the result before replacing it.
sops_write() {
  local before=$work/sops.before.json plain=$work/sops.plain.json new=$work/sops.new.yaml
  local key file keys_before keys_after want got shape_before shape_after tmp
  need_sops
  sops -d --output-type json "$sops_file" >"$before" || die "cannot decrypt $sops_file"
  jq -e 'all(.[]; type == "string")' "$before" >/dev/null ||
    die "$sops_file holds a non-string value: sops-nix cannot render that, fix it before writing"
  cp "$before" "$plain"
  while IFS=$'\t' read -r key file; do
    jq --arg key "$key" --rawfile value "$file" '.[$key] = $value' "$plain" >"$plain.next" ||
      die "cannot stage $key"
    mv -f "$plain.next" "$plain"
  done <"$work/written.tsv"
  jq -r 'to_entries[] | "\(.key): \(.value|tojson)"' "$plain" >"$work/sops.plain.yaml"

  shape_before=$(sops_shape "$sops_file")
  sops -e --filename-override "$sops_rule_path" /dev/stdin <"$work/sops.plain.yaml" >"$new" 2>"$work/sops-encrypt.err" ||
    die "sops -e failed: $(sed -n '1,3p' "$work/sops-encrypt.err")"
  shape_after=$(sops_shape "$new")
  [ -n "$shape_after" ] || die "refusing to write: the new file shows no age recipient"
  [ "$shape_before" = "$shape_after" ] || die "refusing to write: the sops metadata shape would change"

  sops -d --output-type json "$new" >"$work/sops.after.json" || die "the new file does not decrypt"
  keys_before=$(jq -r 'keys[]' "$before" | sort)
  keys_after=$(jq -r 'keys[]' "$work/sops.after.json" | sort)
  [ "$keys_before" = "$keys_after" ] || die "refusing to write: the key set would change"
  while IFS= read -r key; do
    got=$(value_sha "$work/sops.after.json" "$key")
    file=$(awk -F '\t' -v k="$key" '$1 == k { print $2 }' "$work/written.tsv")
    if [ -n "$file" ]; then
      want=$(sha256sum "$file" | cut -d' ' -f1)
    else
      want=$(value_sha "$before" "$key")
    fi
    [ "$got" = "$want" ] || die "refusing to write: value mismatch for $key after re-encryption (value not shown)"
  done <<<"$keys_after"
  jq -e 'all(.[]; type == "string")' "$work/sops.after.json" >/dev/null || die "refusing to write: a value is not a string"

  tmp=$sops_file.tmp.$$
  cp "$new" "$tmp" && chmod 0644 "$tmp"
  mv -f "$tmp" "$sops_file"
  cmp -s "$new" "$sops_file" || die "$sops_file differs from the verified file after install"
  while IFS=$'\t' read -r key _; do
    echo "pim-sync-consent: wrote $key into $sops_file (verified by hash, value not shown)"
  done <"$work/written.tsv"
  : >"$work/written.tsv"
}

ingest_json() { # <sops key> <file holding one JSON document>
  local key=$1 file=$2
  [ -s "$file" ] || die "$file is empty"
  jq -e 'type == "object"' "$file" >/dev/null || die "$file is not a JSON object"
  printf '%s\t%s\n' "$key" "$file" >>"$work/written.tsv"
  sops_write
}

api_get() { # <url> <header file>: HTTP status on stdout, body in $work/api.body
  curl --silent --max-time 30 --output "$work/api.body" --write-out '%{http_code}' --header @"$2" "$1"
}

# Asks Google which account granted a consent BEFORE the token is stored:
# the token JSON does not say (2026-11-29: three of four grants went to
# the other account while every line here named the right one). A calendar
# grant names its account, the primary calendar's id is the email address.
# A contacts grant cannot be identified (people/me needs the profile
# scope), so the contact sets of the accounts are compared instead: an
# identical set means one account granted both. The fingerprints live on
# tmpfs outside the work dir so that `--account personal` and a later
# `--account work` are compared too; they vanish at logout. The access
# token reaches curl through a header file, never a command line.
verify_grant() { # <token file> <expected email> <contacts|calendar> <account name> <sops key>
  local token_file=$1 email=$2 grant=$3 name=$4 key=$5
  local access status reason primary count fingerprint other other_fp compared=false
  access=$(jq -r '.access_token // empty' "$token_file")
  [ -n "$access" ] || die "cannot verify which account granted $key: the token has no access token; NOT stored, run the command again"
  printf 'Authorization: Bearer %s\n' "$access" >"$work/auth.hdr"
  chmod 600 "$work/auth.hdr"
  if [ "$grant" = calendar ]; then
    status=$(api_get "https://www.googleapis.com/calendar/v3/users/me/calendarList/primary" "$work/auth.hdr") || status=000
    reason=$(jq -r '.error.message // empty' "$work/api.body" 2>/dev/null || true)
    [ "$status" = 200 ] ||
      die "cannot verify which account granted $key: Google answered $status${reason:+ ($reason)}; NOT stored, run the command again"
    primary=$(jq -r '.id // empty' "$work/api.body")
    [ "$primary" = "$email" ] ||
      die "refusing to store $key: the consent was granted by '$primary', expected $email; run the command again and use $email on that page"
    echo "pim-sync-consent: verified: the $name calendar grant was granted by $email"
    return 0
  fi
  status=$(api_get "https://people.googleapis.com/v1/people/me/connections?personFields=metadata&pageSize=1000" "$work/auth.hdr") || status=000
  reason=$(jq -r '.error.message // empty' "$work/api.body" 2>/dev/null || true)
  [ "$status" = 200 ] ||
    die "cannot verify which account granted $key: Google answered $status${reason:+ ($reason)}; NOT stored, run the command again"
  count=$(jq -r '.connections | length' "$work/api.body")
  if [ "$count" -eq 0 ]; then
    echo "pim-sync-consent: verified: the $name contacts grant sees no contacts, nothing to compare"
    return 0
  fi
  fingerprint=$(jq -r '[.connections[].resourceName] | sort | join("\n")' "$work/api.body" | sha256sum | cut -c1-16)
  printf '%s\n' "$fingerprint" >"$XDG_RUNTIME_DIR/pim-sync-consent.contacts.$name"
  for other in "${accounts[@]}"; do
    [ "$other" != "$name" ] || continue
    other_fp=$XDG_RUNTIME_DIR/pim-sync-consent.contacts.$other
    [ -s "$other_fp" ] || continue
    [ "$(cat "$other_fp")" != "$fingerprint" ] ||
      die "refusing to store $key: $name and $other see the same contacts, so one account granted both; run the command again for both accounts and check the account on every page"
    compared=true
    echo "pim-sync-consent: verified: the $name contacts grant sees other contacts than $other"
  done
  $compared ||
    echo "pim-sync-consent: verified: the $name contacts grant sees $count contacts; no other account's contacts known yet, the fingerprint is kept for the next grant"
}

open_url() {
  local url_file=$1 unit state
  if [ -n "${WAYLAND_DISPLAY:-}" ] || [ -n "${DISPLAY:-}" ]; then
    xdg-open "$(cat "$url_file")" >/dev/null 2>&1 &
    return 0
  fi
  # A transient user unit carries the graphical session's environment; the
  # URL goes through a file because systemd expands % specifiers in argv.
  # No --wait and no --collect: --wait blocked the launcher until the
  # browser closed whenever the opener became the browser (none running
  # yet), and without --collect a failed opener stays visible as `failed`.
  browser_units=$((browser_units + 1))
  unit="pim-sync-consent-browser-$$-$browser_units"
  # shellcheck disable=SC2016 # the inner sh expands $1, not this shell
  systemd-run --user --quiet --unit="$unit" \
    sh -c 'xdg-open "$(cat "$1")"' _ "$url_file" >/dev/null 2>&1 || return 1
  for _ in 1 2 3; do
    sleep 1
    state=$(systemctl --user show "$unit" -p ActiveState --value 2>/dev/null || true)
    if [ "$state" = failed ]; then
      systemctl --user reset-failed "$unit" 2>/dev/null || true
      return 1
    fi
  done
  # Still running, or already gone after handing the URL to a browser.
  return 0
}

consent() {
  local name=$1 grant=$2 calendar=() token key email url hint log pid waited rc
  if [ "$grant" = calendar ]; then
    calendar=(--calendar)
    token="$name-calendar.json"
  else
    token="$name.json"
  fi
  key=${token_key[$token]}
  email=${account_email[$name]}
  log=$work/auth-$token.log

  rm -f -- "$work/tokens/$token"
  "$pim_sync_bin" auth --account "$name" "${calendar[@]}" \
    --secret "$work/client.json" --tokens-dir "$work/tokens" >"$log" 2>&1 &
  pid=$!
  url=
  for _ in $(seq 1 150); do
    url=$(grep -m1 -o 'https://accounts\.google\.com/[^[:space:]]*' "$log" || true)
    [ -n "$url" ] && break
    kill -0 "$pid" 2>/dev/null || break
    sleep 0.2
  done
  auth_pid=$pid
  if [ -z "$url" ]; then
    wait "$pid" 2>/dev/null || true
    sed -n '1,40p' "$log" >&2
    die "pim-sync auth printed no consent URL for $name ($grant)"
  fi

  # Google opens the consent page on the account the browser used last. On
  # 2026-11-29 that granted three of the four tokens to the other account
  # while every line here named the right one. login_hint pins the page to
  # the intended account; the state check on the redirect is unaffected.
  hint=$(printf '%s' "$email" | jq -sRr @uri)
  case $url in
  *\?*) url="$url&login_hint=$hint" ;;
  *) url="$url?login_hint=$hint" ;;
  esac

  printf 'pim-sync-consent: %s (%s grant): consent as %s\n' "$name" "$grant" "$email"
  printf '%s\n' "$url" >"$work/url.txt"
  if $no_browser; then
    echo "  open in a browser on this host: $url"
  elif ! open_url "$work/url.txt"; then
    echo "  could not open a browser from this shell — open this URL yourself: $url"
  fi

  waited=0
  while [ ! -s "$work/tokens/$token" ]; do
    if ! kill -0 "$pid" 2>/dev/null; then
      wait "$pid" 2>/dev/null || rc=$?
      sed -n '1,40p' "$log" >&2
      die "consent for $name ($grant) ended without a token (rc=${rc:-0})"
    fi
    if [ "$waited" -ge "$consent_timeout" ]; then
      kill "$pid" 2>/dev/null || true
      die "consent for $name ($grant) timed out after ${consent_timeout}s"
    fi
    sleep 1
    waited=$((waited + 1))
  done
  wait "$pid" || die "pim-sync auth failed for $name ($grant) after saving the token"
  auth_pid=
  jq -e '.refresh_token != null' "$work/tokens/$token" >/dev/null || die "$token has no refresh_token"
  verify_grant "$work/tokens/$token" "$email" "$grant" "$name" "$key"
  ingest_json "$key" "$work/tokens/$token"
}

# reseed_tokens copies each rendered seed over the runtime copy. Two guards:
# the rendered seed must equal what sops holds (a host that has not deployed
# the latest consent still renders the previous token, and copying that over
# would look like a re-seed while changing nothing), and every copy is
# verified by bytes afterwards. Only file names are printed.
reseed_tokens() {
  local name key seed runtime seed_sha sops_sha plain changed=0
  sudo -n true 2>/dev/null || die "passwordless sudo is required: the token files belong to pim-sync (mode 0600)"
  need_sops
  plain=$(sops -d --output-type json "$sops_file") || die "cannot decrypt $sops_file"
  for name in personal.json work.json personal-calendar.json work-calendar.json; do
    key=${token_key[$name]}
    seed=$seed_dir/$name
    runtime=$tokens_dir/$name
    [ -e "$seed" ] || die "seed missing: $seed (the module renders the seeds at activation; is pim-sync enabled and deployed?)"
    seed_sha=$(sudo -n sha256sum "$seed" | cut -d' ' -f1)
    sops_sha=$(printf '%s' "$plain" | jq -j --arg key "$key" '.[$key]' | sha256sum | cut -d' ' -f1)
    [ "$seed_sha" = "$sops_sha" ] ||
      die "the rendered seed $name is not what $sops_file holds for $key: this host has not deployed the latest consent yet. Deploy (nix run .#deploy), then run --reseed again."
    if sudo -n cmp -s -- "$seed" "$runtime"; then
      echo "pim-sync-consent: $name already matches its seed"
      continue
    fi
    sudo -n install -m 600 -o pim-sync -g pim-sync "$seed" "$runtime"
    sudo -n cmp -s -- "$seed" "$runtime" || die "$runtime still differs from its seed after install"
    changed=$((changed + 1))
    echo "pim-sync-consent: re-seeded $runtime from its seed (verified by bytes, value not shown)"
  done
  echo "pim-sync-consent: $changed of ${#token_key[@]} token files re-seeded. The next timer run picks them up, or start one now: sudo systemctl start pim-sync.service"
}

# restore_tokens writes each token the sops file holds over the runtime copy,
# straight from sops: the step for a host whose grants died before the deploy
# that renders fresh seeds, where reseed_tokens rightly refuses the stale seed.
# The bytes are the ones the deploy renders (a string value, no trailing
# newline), so --reseed, where it is still due (a host that deployed fresh
# seeds while its runtime copies were dead), finds nothing left to do as long
# as the sync has not refreshed the token since. Every copy is verified by
# bytes afterwards. Only file names are printed.
restore_tokens() {
  local name key runtime plain changed=0
  sudo -n true 2>/dev/null || die "passwordless sudo is required: the token files belong to pim-sync (mode 0600)"
  need_sops
  plain=$work/sops.plain.json
  sops -d --output-type json "$sops_file" >"$plain" || die "cannot decrypt $sops_file"
  chmod 600 "$plain"
  for name in personal.json work.json personal-calendar.json work-calendar.json; do
    key=${token_key[$name]}
    jq -j --arg key "$key" '.[$key]' "$plain" >"$work/tokens/$name"
    chmod 600 "$work/tokens/$name"
    jq -e 'type == "object" and (.refresh_token | type == "string" and length > 0)' "$work/tokens/$name" >/dev/null ||
      die "$sops_file holds no token for $key: nothing was copied"
  done
  for name in personal.json work.json personal-calendar.json work-calendar.json; do
    runtime=$tokens_dir/$name
    if sudo -n cmp -s -- "$work/tokens/$name" "$runtime"; then
      echo "pim-sync-consent: $name already matches sops"
      continue
    fi
    sudo -n install -m 600 -o pim-sync -g pim-sync "$work/tokens/$name" "$runtime"
    sudo -n cmp -s -- "$work/tokens/$name" "$runtime" || die "$runtime still differs from sops after install"
    changed=$((changed + 1))
    echo "pim-sync-consent: restored $runtime from sops (verified by bytes, value not shown)"
  done
  echo "pim-sync-consent: $changed of ${#token_key[@]} token files restored. The next timer run picks them up, or start one now: sudo systemctl start pim-sync.service"
}

cd "$(dirname "$0")/.." || exit 1

if $reseed; then
  reseed_tokens
  exit 0
fi

if $from_sops; then
  restore_tokens
  exit 0
fi

if [ -z "$pim_sync_bin" ]; then
  pim_sync_bin=$(nix build --no-link --print-out-paths --impure --expr \
    '(builtins.getFlake (toString ./.)).inputs.pim-sync.packages.x86_64-linux.default')/bin/pim-sync ||
    die "cannot resolve the pim-sync package from the flake input"
fi
[ -x "$pim_sync_bin" ] || die "pim-sync binary is not executable: $pim_sync_bin"

if [ -n "$client_json" ]; then
  jq -e '(.installed.client_id | type == "string" and length > 0) and (.installed.client_secret | type == "string" and length > 0)' \
    "$client_json" >/dev/null ||
    die "$client_json is not a GCP Desktop client JSON (.installed.client_id / .client_secret missing): download the Desktop-app client, not a Web one"
  need_sops
  ingest_json pim_sync_oauth_client_secret "$client_json"
fi

if [ -n "$secret_file" ]; then
  cp "$secret_file" "$work/client.json"
else
  need_sops
  sops -d --output-type json "$sops_file" | jq -j '.pim_sync_oauth_client_secret' >"$work/client.json"
fi
chmod 600 "$work/client.json"
jq -e '.installed.client_id != null' "$work/client.json" >/dev/null ||
  die "the client secret is still a placeholder: run again with --client-json <downloaded Desktop client JSON>"

for name in "${accounts[@]}"; do
  consent "$name" contacts
  consent "$name" calendar
done

echo "pim-sync-consent: done. Next: $0 --from-sops (it writes the fresh tokens over the runtime copies; no deploy needed), then review the first run in the journal (docs/services/pim-sync.md). --reseed is not part of this: once the sync has refreshed a token the runtime copy owns it."
