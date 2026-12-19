#!/bin/bash
# Require a native build host. If supplied, inspect the app without running it.
set -euo pipefail
[[ $(uname -s) == Darwin && $(uname -m) == arm64 ]] || {
  echo 'Bandroom requires a native Apple silicon Mac environment.' >&2
  exit 1
}
if [[ $# == 0 ]]; then exit 0; fi
[[ $# == 1 ]] || { echo "Usage: $0 [Bandroom.app]" >&2; exit 2; }
contents=$1/Contents
architectures=$(xcrun lipo -archs "$contents/MacOS/Bandroom")
[[ "$architectures" == arm64 ]] || {
  echo "Expected only arm64, found $architectures" >&2
  exit 1
}
[[ $(plutil -extract LSRequiresNativeExecution raw -expect bool "$contents/Info.plist") == true ]] || {
  echo 'Missing native execution requirement' >&2
  exit 1
}
echo 'Mac binary verified (arm64 only, native execution required).'
