#!/bin/bash
# Run on a trusted local checkout. Keep DerivedData across invocations, separate from release archives.
set -euo pipefail
cd "$(dirname "$0")/.."
bash Tests/native-mac.sh
case "${1:-mac}" in
  mac|sim|both) target=${1:-mac} ;;
  *) echo "Usage: $0 [mac|sim|both]" >&2; exit 2 ;;
esac
[[ $# -le 1 && $(uname -s) == Darwin ]] || { echo "Expected a Mac with Xcode" >&2; exit 2; }
key=$(pwd -P | shasum -a 256 | cut -c1-16)
cache=${BANDROOM_DERIVED_DATA:-${TMPDIR:?}/Bandroom-$key}
umask 077
mkdir -p "$cache"
build() {
  local scheme=$1 destination=$2 product=$3
  local start=$SECONDS
  xcodebuild -quiet -project Bandroom.xcodeproj -scheme "$scheme" -configuration Debug \
    -destination "$destination" -derivedDataPath "$cache" \
    CODE_SIGNING_ALLOWED=NO ONLY_ACTIVE_ARCH=YES COMPILER_INDEX_STORE_ENABLE=NO build
  test -d "$cache/Build/Products/$product"
  printf '%s built in %ss\n%s\n' "$scheme" "$((SECONDS-start))" "$cache/Build/Products/$product"
}
if [[ $target != sim ]]; then
  build Bandroom "platform=macOS,arch=arm64" Debug/Bandroom.app
  bash Tests/native-mac.sh "$cache/Build/Products/Debug/Bandroom.app"
fi
if [[ $target != mac ]]; then
  build BandroomMobile "generic/platform=iOS Simulator" Debug-iphonesimulator/BandroomMobile.app
fi
