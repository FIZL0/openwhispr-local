#!/usr/bin/env bash
# The runner's gate: every part that exists gets checked.
set -euo pipefail
cd "$(dirname "$0")/.."
tools/no-telemetry.sh
if [ -x ios/check.sh ]; then ios/check.sh; fi
echo "check ok"
