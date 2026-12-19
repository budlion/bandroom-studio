#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/support.sh"
compile_app_test -Onone -j 6 Tests/EditorCheck.swift Tests/{ArchitectureCheck,CommandHistoryCheck,StageHistoryCheck,NativeCodeCheck,LinkedPatternCheck,StrudelDraftCheck}.swift -o "$d/editor"
cd "$d"
./editor
