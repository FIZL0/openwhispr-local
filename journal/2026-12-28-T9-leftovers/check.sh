#!/usr/bin/env bash
# T9's check on the test iPhone: leave each thing an earlier run can leave, then see that tools/device-test.sh passes.
#   check.sh WORKDIR     WORKDIR: a new folder for the runs' pictures and logs. Needs a build in ios/build.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); root=$(cd "$here/../.." && pwd)
rig=${OWL_IFIZBOX:-$HOME/repos/iFizBox}/tools/ui-15.sh
udid=${IFIZBOX_15_UDID:-00008130-0018450C3661001C}
mkdir "$1"; w=$(cd "$1" && pwd)
t() { "$root/tools/device-test.sh" --no-build "$@"; }

echo "== leave the microphone question open"
IFIZBOX_UI_TIDY=0 t --keep --then "$here/leave-prompt.sh" --out "$w/1-leave"
echo "== a run after it"
t --out "$w/2-prompt" | tee "$w/2.log"
grep 'closed a question left on the screen' "$w/2.log"

echo "== freeze WebDriverAgent"
me=owl-T9-freeze-$$
until sh "$rig" lock $me; do sleep 15; done
trap 'IFIZBOX_UI_TIDY=0 sh "$rig" unlock $me' EXIT
sh "$rig" $me up
pid=$(cd "$HOME/.local/share/ifizbox-rig" && ios --udid="$udid" ps 2>/dev/null |
  python3 -Ic 'import json, sys; print(next(p["Pid"] for p in json.load(sys.stdin) if "WebDriverAgentRunner" in p["Name"]))')
pymobiledevice3 developer dvt signal "$pid" 17 --udid "$udid"  # 17: SIGSTOP on iOS
sleep 1
if curl -s -m 5 http://127.0.0.1:8100/status; then echo "it still answers"; exit 1; fi
IFIZBOX_UI_TIDY=0 sh "$rig" unlock $me
trap - EXIT
echo "== a run after it"
t --out "$w/3-frozen" | tee "$w/3.log"
grep 'does not answer: closing it' "$w/3.log"
echo "check: passed"
