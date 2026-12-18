#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/support.sh"
compile=(xcrun swiftc -swift-version 5 -Onone -j 4 -module-cache-path "$d/cache" "${engine[@]}")
"${compile[@]}" Sources/Devices3.swift Tests/Devices3Test.swift -o "$d/devices"
"$d/devices" "$@"
"${compile[@]}" Sources/{Exchange3,Notation3}.swift Tests/ExchangeCheck.swift -o "$d/exchange"
"$d/exchange"
# Keep layout rules testable without SwiftUI or the audio engine.
xcrun swiftc -swift-version 5 -module-cache-path "$d/cache" Sources/WorkspaceLayout3.swift Tests/WorkspaceCheck.swift -o "$d/workspace"
"$d/workspace"
