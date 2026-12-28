#!/usr/bin/env bash
# The iOS part of the gate (tools/check.sh):
#   1. the app's and keyboard's Info.plist and entitlements say what the spec needs (tests/bundle_check.py)
#   2. every tests/*Tests.swift builds with Sources/Core on Linux and passes. A test of a file outside Core names it in
#      a line of its own: "// sources: Sources/Keyboard/Some.swift" (paths from ios/, split by spaces)
#   3. the app (with FluidAudio and llama.cpp) and the keyboard compile and link for iOS (build.sh --compile)
# Steps 2 and 3 are skipped, with a note, when their toolchain isn't on this machine.
set -euo pipefail
cd "$(dirname "$0")"
python3 -I tests/bundle_check.py

swiftc=${SWIFT_TOOLCHAIN:-$HOME/.local/share/swift/swift-6.4.2-RELEASE-ubuntu24.04}/usr/bin/swiftc
[ -x "$swiftc" ] || swiftc=$(command -v swiftc || true)
if [ -n "$swiftc" ]; then
  mkdir -p build/tests
  # The ubuntu24.04 toolchain wants libncurses.so.6; Arch ships only the wide one (as in build.sh).
  libs=${LD_LIBRARY_PATH:-}
  if [[ "$(ldd "$swiftc" 2>/dev/null || true)" == *'libncurses.so.6 => not found'* ]]; then
    mkdir -p build/libshim && ln -sf /usr/lib/libncursesw.so.6 build/libshim/libncurses.so.6
    libs=$PWD/build/libshim${libs:+:$libs}
  fi
  # The tests' settings (UserDefaults, in ~/.config) and temporary files go to memory: on a busy disk each write can
  # wait for seconds. Without a /dev/shm (not Linux) they go to the usual temporary folder.
  memory=/dev/shm; [ -w "$memory" ] || memory=${TMPDIR:-/tmp}
  scratch=$(mktemp -d "$memory/owl-check.XXXXXX")
  trap 'rm -rf "$scratch"' EXIT
  for test in tests/*Tests.swift; do
    name=$(basename "$test" .swift)
    read -ra extra <<< "$(sed -n 's|^// sources: ||p' "$test" | tr '\n' ' ')"
    LD_LIBRARY_PATH=$libs "$swiftc" -parse-as-library -swift-version 5 -module-name "$name" \
      Sources/Core/*.swift ${extra[@]+"${extra[@]}"} tests/Harness.swift "$test" -o "build/tests/$name"
    code=0
    HOME=$scratch XDG_CONFIG_HOME=$scratch/.config TMPDIR=$scratch timeout 300 "build/tests/$name" || code=$?
    [ "$code" != 124 ] || echo "ios check: $name was stopped: it ran over its 300 s limit"
    [ "$code" = 0 ] || exit "$code"
  done
else
  echo "ios check: Linux tests skipped (no swiftc: set SWIFT_TOOLCHAIN)"
fi

why=$(./build.sh --probe 2>&1) || { echo "ios check: iOS compile skipped (${why//$'\n'/; })"; exit 0; }
./build.sh --compile
echo "ios check ok"
