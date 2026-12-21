#!/usr/bin/env bash
# C06 mechanical split-brain guard.
#
# Catches: a SystemNix module that owns options.services.<name> /
# options.programs.<name> while a local canonical repository under
# ~/projects/<repo> also exports nixosModules declaring the SAME option path,
# unless the SystemNix file imports the upstream module
# (inputs.<repo>.nixosModules...). Both sides declaring the same path means the
# option is defined twice (eval conflict) or silently drifts between copies.
#
# Exemptions (by design):
# - Files mentioning inputs.<repo>.nixosModules import the upstream module, so
#   their option paths (including nested extensions like ai-meter's
#   clients.persistentKey) are layered on top of the canonical owner, not a
#   competing declaration.
# - Test fixtures in local repos (*/tests/*, */test/*) are not canonical
#   module sources.
# - The nixpkgs checkout is public upstream, not a personal canonical repo;
#   SystemNix wrappers intentionally extend nixpkgs services
#   (home-assistant, immich, ...), so it is never compared.
# - SystemNix itself and its stage checkouts are the same config; comparing
#   them trivially matches every module.
#
# Missing ~/projects or no eligible repos (CI/sandbox) => clean SKIP, rc 0.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECTS_DIR="${SPLIT_BRAIN_PROJECTS_DIR:-${HOME}/projects}"
VERBOSE=0
[ "${1:-}" = "--verbose" ] && VERBOSE=1

tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT

modules_scanned=0
owning_files=0
option_paths=0
repos_compared=0
fails=0

# --- Pass 1: collect SystemNix modules that own option paths -----------------
for dir in services desktop; do
  for f in "${ROOT}/modules/nixos/${dir}"/*.nix; do
    [ -f "$f" ] || continue
    modules_scanned=$((modules_scanned + 1))
    grep -q 'flake\.nixosModules\.' "$f" || continue
    if grep -qE 'inputs\.[A-Za-z0-9_.-]+\.nixosModules' "$f"; then
      if [ "$VERBOSE" -eq 1 ]; then echo "SKIP (imports upstream): ${f#"${ROOT}/"}"; fi
      continue
    fi
    opts="$(grep -ohE 'options\.(services|programs)\.[A-Za-z0-9_.-]+' "$f" \
      | sed -E 's/^options\.(services|programs)\.([A-Za-z0-9_-]+).*$/\2/' \
      | sort -u || true)"
    [ -n "$opts" ] || continue
    owning_files=$((owning_files + 1))
    while IFS= read -r opt; do
      option_paths=$((option_paths + 1))
      printf '%s\t%s\n' "$f" "$opt" >>"${tmpdir}/pairs"
      printf '%s\n' "$opt" >>"${tmpdir}/names"
      if [ "$VERBOSE" -eq 1 ]; then echo "CHECK: ${f#"${ROOT}/"} owns options.*.${opt}"; fi
    done <<<"$opts"
  done
done

summary() {
  echo
  echo "Summary: scanned ${modules_scanned} module files; ${owning_files} own option paths (${option_paths} option paths); ${repos_compared} local nixosModules repos compared; ${fails} split-brain hits."
}

if [ ! -d "$PROJECTS_DIR" ]; then
  echo "SKIP: ${PROJECTS_DIR} not found (CI/sandbox) - upstream comparison skipped."
  summary
  exit 0
fi

if [ ! -s "${tmpdir}/names" ]; then
  echo "SKIP: no SystemNix module owns an options.services/programs path - nothing to compare."
  summary
  exit 0
fi

# --- Pass 2: select local repos that export nixosModules ---------------------
for repo_dir in "${PROJECTS_DIR}"/*/; do
  [ -d "$repo_dir" ] || continue
  repo_name="$(basename "$repo_dir")"
  case "$repo_name" in
    SystemNix* | nixpkgs) continue ;; # justified above
  esac
  [ -f "${repo_dir}flake.nix" ] || continue
  grep -qE 'nixosModules[[:space:]]*[=.]' "${repo_dir}flake.nix" || continue
  printf '%s\n' "$repo_dir" >>"${tmpdir}/repos"
done

if [ ! -s "${tmpdir}/repos" ]; then
  echo "SKIP: no local repo under ${PROJECTS_DIR} exports nixosModules - upstream comparison skipped."
  summary
  exit 0
fi

# --- Pass 3: compare option paths against canonical repos --------------------
# Match only a declaration of the exact option path (`options.<kind>.<name> =`),
# not nested sub-options or bare references: split-brain means BOTH sides own
# the same top-level path.
names="$(sed 's/[^A-Za-z0-9_-]/./g' "${tmpdir}/names" | sort -u | paste -sd'|' -)"
regex="options\.(services|programs)\.(${names})[[:space:]]*="

while IFS= read -r repo_dir; do
  repos_compared=$((repos_compared + 1))
  hits="$(grep -rlE --include='*.nix' "$regex" "$repo_dir" 2>/dev/null || true)"
  [ -z "$hits" ] && continue
  while IFS= read -r hit; do
    case "$hit" in
      */tests/* | */test/*) continue ;; # test fixtures, not canonical sources
    esac
    while IFS=$'\t' read -r sys_file opt; do
      if grep -qE "options\.(services|programs)\.${opt}[[:space:]]*=" "$hit"; then
        fails=$((fails + 1))
        echo "FAIL: split-brain on options.*.${opt}"
        echo "  SystemNix owner : ${sys_file#"${ROOT}/"}"
        echo "  Local canonical : ${hit} (repo exports nixosModules and declares the same path)"
        echo "  Fix: import inputs.$(basename "$repo_dir").nixosModules... in the SystemNix module instead of re-declaring the option path."
      fi
    done <"${tmpdir}/pairs"
  done <<<"$hits"
done <"${tmpdir}/repos"

summary
[ "$fails" -eq 0 ]
