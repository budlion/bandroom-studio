#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/support.sh"
compile_app_test -Onone -j 6 Tests/IdeasCheck.swift Tests/PluginCheck.swift Tests/LearningCheck.swift -o "$d/ideas"
cd "$d"
BANDROOM_SOCKET_DIR=$(mktemp -d /private/tmp/bandroom-ideas.XXXXXXXX)
export BANDROOM_SOCKET_DIR
trap 'rm -rf -- "$BANDROOM_SOCKET_DIR"; if [[ -z "${DEST:-}" ]]; then rm -rf -- "$d"; fi' EXIT
./ideas "$@"
