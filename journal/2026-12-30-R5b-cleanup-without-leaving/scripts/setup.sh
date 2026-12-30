. "$root/common.sh"
wda stop "$app"
wda launch "$app" -testKeyboardInput ribbon-sample.wav -testKeyboardCleanup missing -spikeStay off
sleep 3
for step in 1 2 3 4; do
  if wda wait "name == 'setupTryField'" 3 2>/dev/null; then break; fi
  wda tap "name == 'setupNext'" 5 2>/dev/null || true
  wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 4 2>/dev/null || true
done
say "waiting for the models"
wda wait "name == 'setupTryField'" 1500; sleep 2
shot models-ready
wda tap "name == 'setupLater'" 3 2>/dev/null || true
