#!/bin/bash
# Pass --apple-au to include Apple's DLS synth and delay.
set -euo pipefail
source "$(dirname "$0")/support.sh"
cp Art/Ensemble.{dat,json} Art/Jade.json Art/{Erhu,Zheng}*.wav "$d/"
xcrun swiftc -swift-version 5 -O -whole-module-optimization -module-cache-path "$d/cache" \
  "${engine[@]}" Tests/RenderCheck.swift -o "$d/render-check"
"$d/render-check" "$@"
