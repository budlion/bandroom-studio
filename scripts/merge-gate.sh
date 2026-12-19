#!/bin/bash
# Local, fail-fast check of a committed change. Never signs, tags or publishes.
set -euo pipefail
unset CDPATH
if [[ $# -ne 1 || -z "${1:-}" || $1 == -* ]]; then
  echo "Usage: $0 BASE_COMMIT_OR_REF" >&2
  exit 2
fi

# Always create a fresh child, even when the caller supplies an artifact parent.
parent=${BANDROOM_GATE_DIR:-${TMPDIR:-/tmp}}
mkdir -p "$parent"
out=$(cd "$parent" && mktemp -d "$(pwd -P)/bandroom-gate.XXXXXXXX")
echo "Results: $out"
mkdir "$out/logs" "$out/themes"
theme_build=$(mktemp -d "$out/tmp.XXXXXXXX")
report="$out/Report.md"
cd "$(dirname "$0")/.."
start=$SECONDS
current=""
{
  printf '# Bandroom Studio verification\n\n'
  printf 'Started %s UTC on %s, %s.\n\n' "$(date -u +'%Y-%m-%d %H:%M:%S')" "$(uname -s)" "$(uname -m)"
  printf 'Compared `%s` to `%s`.\n\n' "$1" "$(git rev-parse --verify HEAD 2>/dev/null || echo unknown)"
  printf '| Check | Status | Seconds | Log |\n| --- | --- | ---: | --- |\n'
} > "$report"

record() {
  local status=PASS
  if [[ $1 != 0 ]]; then status="FAIL ($1)"; fi
  printf '| %s | %s | %d | [log](logs/%s.log) |\n' \
    "$current" "$status" "$((SECONDS - began))" "$current" >> "$report"
  current=""
}

finish() {
  local code=$? result=PASS
  trap - EXIT INT TERM
  for shot in "$theme_build"/*-*.png; do
    [[ -f "$shot" ]] || continue
    mv "$shot" "$out/themes/" || { if [[ $code == 0 ]]; then code=1; fi; }
  done
  # Keep any uncollected output on failure. Delete only our temporary build.
  if [[ $code == 0 ]]; then rm -rf -- "$theme_build"; fi
  if [[ $code != 0 ]]; then result="FAIL ($code)"; fi
  if [[ -n "$current" ]]; then record "$code"; fi
  {
    printf '\n**%s** in %d seconds.\n' "$result" "$((SECONDS - start))"
    if [[ -f "$out/stress.json" ]]; then printf '\n[CLI stress report](stress.json)\n'; fi
    if [[ -d "$out/packages" ]]; then printf '\n[Unsigned package output](packages/)\n'; fi
    if [[ -d "$out/diagnostics" ]]; then printf '\n[Editor screenshots and test logs](diagnostics/)\n'; fi
    for shot in "$out"/themes/*.png; do
      [[ -f "$shot" ]] || continue
      printf '\n[%s](themes/%s)\n' "${shot##*/}" "${shot##*/}"
    done
  } >> "$report"
  echo "$result — $report"
  exit "$code"
}
trap finish EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

run() {
  local -a codes
  local code
  began=$SECONDS
  current=$1
  shift
  echo "==> $current"
  # tee must not hide the tested command's status. Also fail on a log write error.
  set +e
  "$@" 2>&1 | tee "$out/logs/$current.log"
  codes=("${PIPESTATUS[@]}")
  set -e
  code=${codes[0]}
  if [[ $code == 0 ]]; then code=${codes[1]}; fi
  record "$code"
  return "$code"
}

run repository python3 -I scripts/check-repository.py
run docs-self-test python3 -I scripts/check-docs.py --self-test
run docs-diff python3 -I scripts/check-docs.py --base "$1"
run bundle-self-test python3 -I scripts/check-bundle.py --self-test
run offline-kit bash Tests/offline-kit.sh
run verification env BANDROOM_REPORT="$out/stress.json" BANDROOM_DIAGNOSTICS="$out/diagnostics" \
  bash scripts/verify.sh --with-ios
run themes env DEST="$theme_build" bash Tests/studio3.sh --themes
run package bash scripts/package.sh "${BANDROOM_GATE_VERSION:-3.2.0-dev.1}" "$out/packages"
