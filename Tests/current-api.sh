#!/bin/bash
# Build settings select the oldest supported OS. Check the newest SDK as well,
# so availability guards do not mask deprecated calls in the current path.
set -euo pipefail
cd "$(dirname "$0")/.."
bash Tests/native-mac.sh
flags=(-swift-version 5 -typecheck -whole-module-optimization -warnings-as-errors)
help=$(xcrun swiftc -frontend -help-hidden)
if [[ "$help" == *-warn-soft-deprecated* ]]; then
  flags+=(-Xfrontend -warn-soft-deprecated)
  echo "Including soft deprecations"
else
  echo "Compiler does not support soft deprecation diagnostics"
fi
check_api() {
  local sdk=$1 target=$2 suffix=$3 version
  version=$(xcrun --sdk "$sdk" --show-sdk-version)
  echo "Checking $sdk $version (arm64)"
  xcrun swiftc "${flags[@]}" -target "arm64-apple-$target$version$suffix" \
    -sdk "$(xcrun --sdk "$sdk" --show-sdk-path)" Sources/*.swift
}
check_api macosx macosx ""
if [[ ${1:-} == --with-ios ]]; then check_api iphonesimulator ios -simulator; fi
