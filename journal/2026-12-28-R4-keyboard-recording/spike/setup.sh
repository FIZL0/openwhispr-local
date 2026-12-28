#!/usr/bin/env bash
# Install the spike on the iPhone 15 Pro and turn its keyboard on with Full Access. Needs the lock (owl-R4).
set -euo pipefail
rig=/home/ryha/repos/iFizBox/tools/ui-15.sh
spike=/home/ryha/.cache/claude-tmp/claude-1000/s/197938381841/scratchpad/spike
app=com.ryha.openwhisprlocal
ui() { sh "$rig" owl-R4 "$@"; }
wda() { python3 -I /home/ryha/runs/openwhispr-local/s1/tools/wda.py "$@"; }
ui up
ui wake
wda dismiss
ui install "$spike/ios/build/OpenWhisprLocal-device.ipa" --as-is
wda launch "$app" -testPage -testReset -testKeepModels
sleep 3
for try in 1 2 3 4 5; do
  wda stop com.apple.Preferences
  ui open "App-prefs:$app"
  if wda tap "name == 'KEYBOARDS'" 5 2>/dev/null; then break; fi
  [ $try != 5 ]
done
wda on "type == 'XCUIElementTypeSwitch' AND name == '$app.keyboard'"
wda on "type == 'XCUIElementTypeSwitch' AND label CONTAINS 'Full Access'"
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 4 2>/dev/null || true
echo setup done
