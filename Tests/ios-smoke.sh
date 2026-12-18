#!/bin/bash
# A disposable simulator keeps real projects, ports and microphone grants out of the test.
set -euo pipefail
cd "$(dirname "$0")/.."
out=$1
mkdir -p "$out"
out=$(cd "$out" && pwd -P)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/bandroom-ui.XXXXXXXX")
device=""
cleanup() {
  if [[ -n "$device" ]]; then xcrun simctl delete "$device" || true; fi
  rm -rf -- "$tmp"
}
trap cleanup EXIT
cp -R Sources Art Icons.xcassets project.yml Tests/Mobile "$tmp/"
cd "$tmp"
cat >> project.yml <<'YAML'
  StageLifecycle:
    type: bundle.ui-testing
    platform: iOS
    deploymentTarget: "17.0"
    sources: [Mobile]
    settings:
      PRODUCT_BUNDLE_IDENTIFIER: studio.rebuilt.bandroom3.lifecycle
      TEST_TARGET_NAME: BandroomMobile
    dependencies:
      - target: BandroomMobile
schemes:
  Lifecycle:
    build:
      targets:
        BandroomMobile: all
        StageLifecycle: [test]
    test:
      targets: [StageLifecycle]
YAML
xcodegen generate
build=(xcodebuild -quiet -project Bandroom.xcodeproj -scheme Lifecycle -derivedDataPath "$tmp/DerivedData"
  -parallel-testing-enabled NO COMPILER_INDEX_STORE_ENABLE=NO)
if [[ ${2:-} == --build-only ]]; then
  "${build[@]}" -destination 'generic/platform=iOS Simulator' build-for-testing
  exit
fi
selection=$(xcrun simctl list devices available --json | python3 -c '
import json,sys
pairs=[(r, d) for r,ds in json.load(sys.stdin)["devices"].items() for d in ds
       if ".iOS-" in r and d["name"].startswith("iPhone") and d.get("deviceTypeIdentifier")]
if not pairs: sys.exit("No iOS runtime with a compatible iPhone")
r,d=max(pairs,key=lambda pair:(tuple(map(int,pair[0].split(".iOS-")[-1].split("-"))),pair[1]["name"]))
print(d["deviceTypeIdentifier"],r)')
read -r model runtime <<< "$selection"
device=$(xcrun simctl create Bandroom-QA "$model" "$runtime")
xcrun simctl bootstatus "$device" -b
"${build[@]}" -destination "platform=iOS Simulator,id=$device" \
  -resultBundlePath "$out/Lifecycle.xcresult" test
