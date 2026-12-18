#!/bin/bash
# Compile the actual DSP and score sources. No audio device or UI is opened.
set -euo pipefail
source "$(dirname "$0")/support.sh"
cp Art/* "$d/"
src=(Sources/{Hall,HallDSP,Guitar,Audio,Ensemble,Song,Catalog,Canon,Arrangements,Routing}.swift)
suite=Stress
if [[ "${1:-}" == "--soak" ]]; then suite=Soak; fi
xcrun swiftc -swift-version 5 -O -whole-module-optimization -module-cache-path "$d/cache" \
  "${src[@]}" "Tests/$suite.swift" -o "$d/$suite"
cd "$d"
"./$suite"
