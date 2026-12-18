#!/bin/bash
# The executable uses a private in-memory receiver. No MIDI ports are opened.
set -euo pipefail
source "$(dirname "$0")/support.sh"
compile_app_test -Onone -j 4 Tests/MIDIClockBench.swift -o "$d/midi-clock-bench"
"$d/midi-clock-bench"
