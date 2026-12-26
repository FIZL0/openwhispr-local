#!/usr/bin/env bash
# The iOS part of the gate (tools/check.sh):
#   1. the app's and keyboard's Info.plist and entitlements say what the spec needs (tests/bundle_check.py)
#   2. the app (with FluidAudio and llama.cpp) and the keyboard compile and link for iOS (build.sh --compile)
# Step 2 is skipped, with a note, when the toolchain isn't on this machine (build.sh --probe says what is missing).
set -euo pipefail
cd "$(dirname "$0")"
python3 -I tests/bundle_check.py
why=$(./build.sh --probe 2>&1) || { echo "ios check: iOS compile skipped (${why//$'\n'/; })"; exit 0; }
./build.sh --compile
echo "ios check ok"
