#!/bin/bash
# Build testable, unsigned archives. This script never signs or publishes.
set -euo pipefail
unset CDPATH
invalid() { echo "$*" >&2; exit 2; }
[[ $# -eq 2 && -n ${2:-} ]] || invalid "Usage: $0 VERSION EMPTY_OUTPUT_DIRECTORY"
version=$1
number='(0|[1-9][0-9]*)'
identifier="($number|[0-9]*[A-Za-z-][0-9A-Za-z-]*)"
pattern="^$number\\.$number\\.$number(-$identifier(\\.$identifier)*)?$"
[[ ${#version} -le 64 && $version =~ $pattern ]] || invalid "Expected e.g. 3.0.0 or 3.0.0-rc.1"

# Resolve the caller's destination before changing directories. Never clean it.
out=$2
[[ $out == /* ]] || out="$PWD/$out"
[[ ! -L $out ]] || invalid "Refusing a symbolic link as output"
mkdir -p "$out"
out=$(cd "$out" && pwd -P)
check_empty() {
  local entry
  for entry in "$out"/* "$out"/.[!.]* "$out"/..?*; do
    if [[ -e $entry || -L $entry ]]; then invalid "Output must be empty: $out"; fi
  done
}
check_empty
cd "$(dirname "$0")/.."
bash Tests/native-mac.sh
repo=$PWD
scratch=$(cd "${TMPDIR:-/tmp}" && mktemp -d "$PWD/bandroom-package.XXXXXXXX")
trap 'rm -rf -- "$scratch"' EXIT
export HOME="$scratch/home" CFFIXED_USER_HOME="$scratch/home" TMPDIR="$scratch/tmp/"
mkdir -p "$HOME/Library/Preferences" "$TMPDIR" "$scratch/src" "$scratch/dist"

prefix="Bandroom-Studio-$version"
build_release() {
  echo "Building $1 for $2 ($3)"
  xcodebuild -quiet -project Bandroom.xcodeproj -scheme "$1" -configuration Release \
    -destination "generic/platform=$2" -derivedDataPath "$scratch/build" \
    "ARCHS=$3" ONLY_ACTIVE_ARCH=NO MARKETING_VERSION="${version%%-*}" \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO COMPILER_INDEX_STORE_ENABLE=NO build
}

# Include upstream credits with every download. Omit Finder metadata and xattrs.
archive() {
  local dir="$scratch/$1" zip="$scratch/dist/$1.zip"
  if [[ "$1" != "$kit" ]]; then
    mkdir -p "$dir/Art"
    cp "$repo"/{LICENSE,NOTICE,THIRD_PARTY_NOTICES.md} "$dir/"
    cp "$repo"/Art/*.txt "$dir/Art/"
  fi
  ditto -c -k --keepParent --norsrc --noacl --noextattr "$dir" "$zip"
  unzip -tq "$zip"
}

# Reject missing offline targets before starting either Apple build.
kit="$prefix-docs-and-skill"
bash scripts/stage-docs.sh "$scratch/$kit"
archive "$kit"
cp -R Bandroom.xcodeproj Sources Art Config Icons.xcassets "$scratch/src/"
cd "$scratch/src"
xcodebuild -version
build_release Bandroom macOS arm64
build_release BandroomMobile "iOS Simulator" arm64

products="$scratch/build/Build/Products"
mac="$prefix-macOS-arm64-unsigned"
ios="$prefix-iOS-Simulator-arm64-unsigned"
mkdir -p "$scratch/$mac" "$scratch/$ios"
ditto "$products/Release/Bandroom.app" "$scratch/$mac/Bandroom.app"
ditto "$products/Release-iphonesimulator/BandroomMobile.app" "$scratch/$ios/BandroomMobile.app"
bash "$repo/Tests/native-mac.sh" "$scratch/$mac/Bandroom.app"
[[ $(xcrun lipo -archs "$scratch/$ios/BandroomMobile.app/BandroomMobile") == arm64 ]] || invalid "Expected arm64 simulator"
for asset in Art/*; do
  for target in "$scratch/$mac/Bandroom.app/Contents/Resources" "$scratch/$ios/BandroomMobile.app"; do
    resource="$target/${asset##*/}"
    [[ -s $resource ]] || { echo "Missing packaged resource: $resource" >&2; exit 1; }
    # Xcode can re-encode PNGs during an iOS release build.
    if [[ $asset != *.png ]]; then cmp "$asset" "$resource"; fi
  done
done
archive "$mac"
archive "$ios"

# Exercise the actual downloaded layout, including launcher permissions and resources.
cd "$scratch/dist"
ditto -x -k "$mac.zip" "$scratch/check"
ditto -x -k "$kit.zip" "$scratch/check"
bash "$repo/Tests/native-mac.sh" "$scratch/check/$mac/Bandroom.app"
export BANDROOM_BIN="$scratch/check/$mac/Bandroom.app/Contents/MacOS/Bandroom"
"$scratch/check/$kit/bandroom-studio/scripts/bandroom" studio --from demo \
  --out "$scratch/render" --only audio > "$scratch/report.json"
[[ -s "$scratch/render/mix.wav" && -s "$scratch/render/project.json" ]]
"$scratch/check/$kit/bandroom-studio/scripts/bandroom" studio \
  --from "$scratch/check/$kit/Examples/Canon.strudel" --only strudel-source \
  --out "$scratch/roundtrip" > "$scratch/strudel.json"
cmp "$scratch/roundtrip/original.strudel" "$repo/Examples/Canon.strudel"
launcher="$scratch/check/$kit/bandroom-studio/scripts/bandroom"
printf '%s\n' 'studio.note(0,60,0,1);studio.note(0,64,2,1);' > "$scratch/notes.js"
"$launcher" studio --from blank --js "$scratch/notes.js" --only project --out "$scratch/notes" > "$scratch/notes.json"
"$launcher" studio --from "$scratch/notes/project.json" --scope 0 1 0 \
  --plugin "$scratch/check/$kit/Examples/Chamber-Pulse.plugin.json" > "$scratch/pulse.json"
"$launcher" studio --from "$scratch/notes/project.json" --scope 0 1 0 \
  --proposal "$scratch/pulse.json" > "$scratch/proposal.json"
shasum -a 256 ./*.zip > SHA256SUMS
check_empty
cp -n ./*.zip SHA256SUMS "$out/"
cd "$out"
shasum -a 256 --check SHA256SUMS
