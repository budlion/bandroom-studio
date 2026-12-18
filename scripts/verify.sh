#!/bin/bash
# Reproduce the release checks using the project in this checkout.
set -euo pipefail

if [[ $# -gt 1 || ( $# -eq 1 && "${1:-}" != --with-ios ) ]]; then
  echo "Usage: $0 [--with-ios]" >&2
  exit 2
fi
cd "$(dirname "$0")/.."
if [[ ! -f Bandroom.xcodeproj/project.pbxproj ]]; then
  echo "Missing Bandroom.xcodeproj. Check out the complete repository." >&2
  exit 1
fi

# Keep Xcode's workspace metadata, builds, preferences and exports off the checkout.
scratch=$(cd "${TMPDIR:-/tmp}" && mktemp -d "$PWD/bandroom-verify.XXXXXXXX")
trap 'rm -rf -- "$scratch"' EXIT
export HOME="$scratch/home" CFFIXED_USER_HOME="$scratch/home" TMPDIR="$scratch/tmp/"
mkdir -p "$HOME/Library/Preferences" "$TMPDIR" "$scratch/tree"
cp -R Bandroom.xcodeproj Sources Art Icons.xcassets Tests "$scratch/tree/"
cd "$scratch/tree"

xcodebuild -version
build_release() {
  echo "Building $1 for $2"
  xcodebuild -quiet -project Bandroom.xcodeproj -scheme "$1" -configuration Release \
    -destination "$2" -derivedDataPath "$scratch/build" \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO COMPILER_INDEX_STORE_ENABLE=NO build
}
build_release Bandroom "platform=macOS,arch=$(uname -m)"
if [[ "${1:-}" == --with-ios ]]; then
  build_release BandroomMobile "generic/platform=iOS Simulator"
fi

echo "Running CLI stress tests"
binary="$scratch/build/Build/Products/Release/Bandroom.app/Contents/MacOS/Bandroom"
python3 -I Tests/Stress3.py "$binary" "${BANDROOM_REPORT:-$scratch/stress.json}"

echo "Checking simulated input, MIDI, MusicXML and notation"
DEST="$scratch/modules" bash Tests/check-modules.sh
echo "Checking offline audio rendering"
DEST="$scratch/render" bash Tests/render3.sh
echo "Checking one-shot proposals, undo, routing permissions, recovery and playback loops"
DEST="$scratch/ideas" bash Tests/ideas3.sh
echo "All Bandroom Studio checks passed."
