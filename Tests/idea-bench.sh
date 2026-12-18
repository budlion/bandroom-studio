#!/bin/bash
# Opt-in, local only. Pass DEST separately to keep the compiler's module cache.
set -euo pipefail
output=""
iterations=3
usage() {
  echo "Usage: Tests/idea-bench.sh --output DIRECTORY [--iterations 3]"
}
while [[ $# -gt 0 ]]; do
  case "$1" in
    --output) output="$2"; shift 2 ;;
    --iterations) iterations="$2"; shift 2 ;;
    --help|-h) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done
if [[ -z "$output" || ! "$iterations" =~ ^([1-9]|[1-9][0-9]|100)$ ]]; then
  usage >&2
  exit 2
fi
mkdir -p "$output"
output=$(cd "$output" && pwd -P)
source "$(dirname "$0")/support.sh"
cp Art/Ensemble.{dat,json} Art/Jade.json Art/{Erhu,Zheng}*.wav "$d/"
xcrun swiftc -swift-version 5 -O -whole-module-optimization -module-cache-path "$d/cache" \
  "${engine[@]}" Sources/{Production3,Strudel3,Proposals3,Audition3,ScoreScript,Language,Exchange3,Notation3}.swift \
  Tests/IdeaBench.swift -o "$d/idea-bench"
"$d/idea-bench" "$output" "$iterations"
