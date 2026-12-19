#!/bin/bash
# Shared by the portable CI check and the archive builder. Only stage into a fresh folder.
set -euo pipefail
unset CDPATH
[[ $# -eq 1 && -n ${1:-} ]] || { echo "Usage: $0 NEW_DIRECTORY" >&2; exit 2; }
docs=$1
[[ $docs == /* ]] || docs="$PWD/$docs"
mkdir "$docs"
cd "$(dirname "$0")/.."
mkdir "$docs/Art"
cp LICENSE NOTICE THIRD_PARTY_NOTICES.md "$docs/"
cp Art/*.txt "$docs/Art/"
# Package only the documented files. In particular, omit any local runtime-path.
mkdir -p "$docs/docs"/{pdf,audio,images} "$docs/bandroom-studio"/{agents,references,scripts} "$docs/Examples"
cp README.md CONTRIBUTING.md RELEASE_NOTES.md "$docs/"
cp docs/Getting-Started.zh-CN.md docs/RELEASING.md "$docs/docs/"
cp docs/Interaction-Motion.md docs/Studio-Guide.md "$docs/docs/"
cp docs/{Architecture-3.2,Architecture-Review-2026-12-19,Engineering-Review,Verification,Validation-Studio-3.2,Verification-2026-12-18,Strudel,Take-Transfer,Agent-Capabilities,Strudel-Live-Decision,MIDI-Clock,Validation-3.0.0}.md "$docs/docs/"
cp docs/pdf/Bandroom-Studio-Architecture-3.2.pdf docs/pdf/Bandroom-Engineering-Review-2026-12-18.pdf "$docs/docs/pdf/"
cp docs/images/{Bandroom.svg,Session.png} "$docs/docs/images/"
cp docs/pdf/Bandroom-Studio-{Architecture-zh-CN,Guide-en,Guide-zh-CN}.pdf "$docs/docs/pdf/"
cp docs/images/{Automation,BlueprintEN,Mixer,Stage,PianoHints,CandyPurple,CandyPink,CandyBlue,CandyGreen,Celadon,Mint,Rose,Sky}.png "$docs/docs/images/"
cp docs/images/{Arrange,LargeKeys,GraphWorkspace}.png "$docs/docs/images/"
cp docs/audio/{Jiangyue,Twin}.mp3 "$docs/docs/audio/"
cp Examples/*.js Examples/*.strudel Art/*.plugin.json "$docs/Examples/"
cp bandroom-studio/SKILL.md "$docs/bandroom-studio/"
cp bandroom-studio/agents/openai.yaml "$docs/bandroom-studio/agents/"
cp bandroom-studio/references/*.{md,js} "$docs/bandroom-studio/references/"
cp bandroom-studio/scripts/bandroom "$docs/bandroom-studio/scripts/"
python3 -I scripts/check-bundle.py "$docs" --commit "$(git rev-parse HEAD)"
