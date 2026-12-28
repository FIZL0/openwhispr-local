#!/usr/bin/env bash
# T9a's check on the test iPhone: a downloaded model is still there after tools/device-test.sh --keep closed a question
# left on the screen and uninstalled the app.
#   check.sh WORKDIR     WORKDIR: a new folder for the runs' pictures and logs. Needs a build in ios/build.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); root=$(cd "$here/../.." && pwd)
mkdir "$1"; w=$(cd "$1" && pwd)
t() { "$root/tools/device-test.sh" --no-build "$@"; }

echo "== download Ribbon 1, then leave the microphone question open"
IFIZBOX_UI_TIDY=0 t --keep --then "$here/model-then-prompt.sh" --out "$w/1-leave"
echo "== a run with --keep after it"
t --keep --then "$here/model-stayed.sh" --out "$w/2-keep" | tee "$w/2.log"
grep 'closed a question left on the screen' "$w/2.log"
echo "== a run that cleans up"
t --out "$w/3-clean"
echo "check: passed"
