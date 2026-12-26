# For tools/device-test.sh --then: two checks from the "Try these by hand" list, on the test iPhone.
#   1. The cleanup server's Test button, against a server elsewhere: OWL_SERVER (address), OWL_SERVER_KEY, OWL_SERVER_MODEL.
#   2. Spoken marks in a Raw dictation: run with --wav, a recording that says "question mark", "comma", "new line" …
say "the cleanup server's Test button"
open_app; wda tap "name == 'openSettings'"; sleep 1
wda tap "label BEGINSWITH 'Cleanup server'"; sleep 1
wda tap "name == 'serverAddress'"; sleep 1; ui type "$OWL_SERVER"
wda tap "name == 'serverKey'"; sleep 1; ui type wrong
wda tap "name == 'serverModel'"; sleep 1; ui type "$OWL_SERVER_MODEL"
wda tap "name == 'testServer'"
say "wrong key: $(wda text "name == 'testOutcome'" 70)"
shot server-wrong-key
wda tap "name == 'serverKey'"; sleep 1; ui type "$OWL_SERVER_KEY"
wda tap "name == 'testServer'"
said=$(wda text "name == 'testOutcome'" 70)
say "right key: $said"
shot server-right-key

say "downloading Ribbon 1"
open_app; wda tap "name == 'openSettings'"; wda tap "label BEGINSWITH 'Models'"
wda tap "label == 'Download Ribbon 1'" 5
wda wait "name BEGINSWITH 'status ribbon' AND (value CONTAINS 'downloaded' OR label CONTAINS 'downloaded')" 900
say "spoken marks, Raw, into the test app's own field"
open_app -testInput "$input"; sleep 1
wda tap "label == 'Debug'"; wda tap "label == 'Start session'"
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 3 2>/dev/null || true
wait_log 'Ribbon 1 loaded' 120
wda tap "name == 'BackButton'"; sleep 1
wda tap "name == 'tryField'"; use_keyboard
wda key Raw; sleep 1; wda key Dictate; sleep "${OWL_SPEECH_SECS:-9}"; wda key Stop; sleep 5
shot spoken-marks
wda text "name == 'tryField'" | tee "$out/spoken-marks.txt"
app_log; tail -6 "$out/app-log.txt"
