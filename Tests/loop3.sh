#!/bin/bash
set -euo pipefail
if [[ $# -ne 1 || ! -f "$1" ]]; then
  echo "Usage: $0 path/to/project.json" >&2
  exit 2
fi
project=$(cd "$(dirname "$1")" && pwd -P)/$(basename "$1")
source "$(dirname "$0")/support.sh"
cp Art/Ensemble.{dat,json} Art/Jade.json Art/{Erhu,Zheng}*.wav "$d/"
xcrun swiftc -swift-version 5 -O -whole-module-optimization -module-cache-path "$d/cache" \
  "${engine[@]}" Tests/Loop3.swift -o "$d/loop-check"
"$d/loop-check" "$project"
