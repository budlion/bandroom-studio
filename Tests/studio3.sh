#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/support.sh"
compile_app_test -Onone -j 6 Tests/StudioCheck.swift -o "$d/check3"
ditto Icons.xcassets "$d/Icons.xcassets"
cd "$d"
./check3 "$@"
