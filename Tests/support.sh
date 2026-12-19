#!/bin/bash
# Sourced by the standalone test runners. An explicit DEST keeps artifacts
# for inspection or a subsequent live test. Otherwise clean up on exit.
if [[ -n "${DEST:-}" ]]; then
  mkdir -p "$DEST"
  d=$(cd "$DEST" && pwd -P)
else
  d=$(cd "${TMPDIR:-/tmp}" && mktemp -d "$PWD/bandroom-tests.XXXXXXXX")
  trap 'rm -rf -- "$d"' EXIT
fi
cd "$(dirname "${BASH_SOURCE[0]}")/.."
bash Tests/native-mac.sh
export HOME="$d/home" CFFIXED_USER_HOME="$d/home" TMPDIR="$d/tmp/"
swift_test=(xcrun swiftc -swift-version 5 -target arm64-apple-macosx14.0 -D BANDROOM_TESTING)
mkdir -p "$HOME/Library/Preferences" "$TMPDIR"

engine=(Sources/{Song,Routing,Guitar,Hall,Catalog,Arrangements,Audio,HallDSP,Ensemble,Opus,ProjectData3,Master3,Render3,Library3,Plugins3,AUSource3}.swift)
compile_app_test() {
  local files=() file
  for file in Sources/*.swift; do
    if [[ "$file" != Sources/App.swift ]]; then files+=("$file"); fi
  done
  cp Art/* "$d/"
  "${swift_test[@]}" -module-cache-path "$d/cache" "${files[@]}" "$@"
}

start_test_server() {
  # Keep the socket path short enough for sockaddr_un, even under a long TMPDIR.
  cd "$d"
  BANDROOM_SOCKET_DIR=$(mktemp -d /private/tmp/bandroom-live.XXXXXXXX)
  export BANDROOM_SOCKET_DIR
  "$1" "$2" >"$3" 2>&1 &
  server_pid=$!
  trap 'touch "$BANDROOM_SOCKET_DIR/stop"; wait "$server_pid" || true; rm -rf -- "$BANDROOM_SOCKET_DIR"' EXIT
  for i in {1..100}; do
    if [[ -S "$BANDROOM_SOCKET_DIR/live.sock" ]]; then return; fi
    if ! kill -0 "$server_pid" 2>/dev/null; then break; fi
    sleep 0.1
  done
  echo "Could not start the test server. See $d/$3." >&2
  exit 1
}
