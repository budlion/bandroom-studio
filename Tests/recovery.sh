#!/bin/bash
# Uses only synthetic note events, an offline bounce and a private recovery folder.
set -euo pipefail
source "$(dirname "$0")/support.sh"
compile_app_test -Onone -j 6 Tests/RecoveryCheck.swift -o "$d/recovery"
cd "$d"
./recovery
