#!/bin/bash
# Stage the real allowlist on Linux or macOS. A link that works in a checkout
# can still point at a report that the offline download omits.
set -euo pipefail
unset CDPATH
cd "$(dirname "$0")/.."
root=$(mktemp -d "${TMPDIR:-/tmp}/bandroom-kit.XXXXXXXX")
trap 'rm -rf -- "$root"' EXIT
kit="$root/Offline guide"
bash scripts/stage-docs.sh "$kit"
report=Validation-Studio-3.2.md
cmp "docs/$report" "$kit/docs/$report"
grep -Fq "($report)" "$kit/docs/Verification.md"
[[ ! -e "$kit/bandroom-studio/scripts/runtime-path" ]]
mv "$kit/docs/$report" "$root/omitted.md"
if python3 -I scripts/check-bundle.py "$kit" > "$root/missing.log" 2>&1; then
  echo "Missing offline validation report was accepted" >&2
  exit 1
fi
grep -Fq "docs/Verification.md missing offline target — $report" "$root/missing.log"
echo "Offline report present, linked and required. No local runtime path."
