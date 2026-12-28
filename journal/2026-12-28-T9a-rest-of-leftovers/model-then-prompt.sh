# A --then file for tools/device-test.sh (check.sh here): downloads Ribbon 1, then ends the run with iOS's question
# about the microphone still on the screen.
open_app; wda tap "name == 'openSettings'"; wda tap "label BEGINSWITH 'Models'"
wda tap "label == 'Download Ribbon 1'" 5
wda wait "name BEGINSWITH 'status ribbon' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" 1200
shot model-downloaded
. "$root/journal/2026-12-28-T9-leftovers/leave-prompt.sh"
