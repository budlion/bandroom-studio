#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/support.sh"
cp Tests/example.js "$d/"
compile_app_test -O -whole-module-optimization Tests/Check.swift -o "$d/check"
cd "$d"
./check "$@"
