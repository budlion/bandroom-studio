#!/bin/bash
# Reproduce the release checks using the project in this checkout.
set -euo pipefail
unset CDPATH

if [[ $# -gt 1 || ( $# -eq 1 && "${1:-}" != --with-ios ) ]]; then
  echo "Usage: $0 [--with-ios]" >&2
  exit 2
fi
report=${BANDROOM_REPORT:-}
if [[ -n "$report" && "$report" != /* ]]; then report="$PWD/$report"; fi
diagnostics=${BANDROOM_DIAGNOSTICS:-}
if [[ -n "$diagnostics" ]]; then
  mkdir "$diagnostics"
  diagnostics=$(cd "$diagnostics" && pwd -P)
fi
cd "$(dirname "$0")/.."
bash Tests/native-mac.sh
if [[ ! -f Bandroom.xcodeproj/project.pbxproj ]]; then
  echo "Missing Bandroom.xcodeproj. Check out the complete repository." >&2
  exit 1
fi

# Keep Xcode's workspace metadata, builds, preferences and exports off the checkout.
scratch=$(cd "${TMPDIR:-/tmp}" && mktemp -d "$PWD/bandroom-verify.XXXXXXXX")
cleanup() {
  local code=$? file
  trap - EXIT
  if [[ -n "$diagnostics" ]]; then
    for file in "$scratch"/ideas/Learn-*.png "$scratch"/editor/Editor*.png "$scratch"/stage/live-host.log \
        "$scratch"/studio/live3.log "$scratch"/dsp.json; do
      [[ -f "$file" ]] || continue
      cp "$file" "$diagnostics/" || { if [[ $code == 0 ]]; then code=1; fi; }
    done
  fi
  rm -rf -- "$scratch"
  exit "$code"
}
trap cleanup EXIT
export HOME="$scratch/home" CFFIXED_USER_HOME="$scratch/home" TMPDIR="$scratch/tmp/"
mkdir -p "$HOME/Library/Preferences" "$TMPDIR" "$scratch/tree"
cp -R Bandroom.xcodeproj Sources Art Config Icons.xcassets Tests Examples "$scratch/tree/"
cd "$scratch/tree"

xcodebuild -version
build_release() {
  echo "Building $1 for $2"
  xcodebuild -quiet -project Bandroom.xcodeproj -scheme "$1" -configuration Release \
    -destination "$2" -derivedDataPath "$scratch/build" \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO COMPILER_INDEX_STORE_ENABLE=NO SWIFT_TREAT_WARNINGS_AS_ERRORS=YES build
}
build_release Bandroom "platform=macOS,arch=arm64"
bash Tests/native-mac.sh "$scratch/build/Build/Products/Release/Bandroom.app"
if [[ "${1:-}" == --with-ios ]]; then
  build_release BandroomMobile "generic/platform=iOS Simulator"
fi

binary="$scratch/build/Build/Products/Release/Bandroom.app/Contents/MacOS/Bandroom"
echo "Checking Strudel examples, CLI conversions and invalid input"
python3 -I Tests/StrudelCheck.py "$binary"
echo "Checking the capability map, rejected requests and matched-level comparisons"
python3 -I Tests/CapabilityCheck.py "$binary"
echo "Running CLI stress tests"
python3 -I Tests/Stress3.py "$binary" "${report:-$scratch/stress.json}"

echo "Checking simulated input, MIDI, MusicXML and notation"
DEST="$scratch/modules" bash Tests/check-modules.sh
echo "Checking offline audio rendering"
DEST="$scratch/render" bash Tests/render3.sh
echo "Checking proposals, undo, routing permissions, recovery and playback loops"
DEST="$scratch/ideas" bash Tests/ideas3.sh --lessons
echo "Checking editor transactions and recovery"
DEST="$scratch/editor" bash Tests/editor.sh
DEST="$scratch/recovery" bash Tests/recovery.sh

# Each IPC client needs its matching test host and fixtures. Never attach to a user's app.
echo "Checking the performance desk, keyboard ranges, scripts and live control"
DEST="$scratch/stage" bash Tests/run.sh --callback
DEST="$scratch/stage" BANDROOM_BIN="$binary" bash Tests/live.sh
echo "Checking Studio transactions and live control"
DEST="$scratch/studio" bash Tests/studio3.sh
DEST="$scratch/studio" BANDROOM_BIN="$binary" bash Tests/live3.sh

echo "Checking 16 renders of one frozen Studio project"
"$binary" --cli studio --from demo --only project --out "$scratch/fixture"
DEST="$scratch/loop" bash Tests/loop3.sh "$scratch/fixture/project.json"
echo "Checking polyphony, pedal chains and DSP stability"
DEST="$scratch/dsp" bash Tests/stress.sh | tee "$scratch/dsp.json"
bash Tests/current-api.sh "$@"
echo "All Bandroom Studio checks passed."
