#!/bin/bash
# Run in a logged-in macOS session. Use the real app scene with an isolated home.
set -euo pipefail
source "$(dirname "$0")/support.sh"
sed 's/Root3(s: studio).frame/Root3(s: studio).onAppear { DispatchQueue.main.async { SwitchCheck.inspect(studio) } }.frame/' \
  Sources/App.swift > "$d/Entry.swift"
grep -q 'SwitchCheck.inspect' "$d/Entry.swift"
compile_app_test -Onone -j 5 "$d/Entry.swift" Tests/WorkspaceSwitch.swift -o "$d/switch-check"
cd "$d"
python3 -c 'import subprocess,sys; sys.exit(subprocess.run(["./switch-check"], timeout=70).returncode)'
