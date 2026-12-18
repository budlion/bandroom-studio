#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/support.sh"
compile_app_test -Onone -j 6 Tests/EditorCheck.swift -o "$d/editor"
cd "$d"
./editor
