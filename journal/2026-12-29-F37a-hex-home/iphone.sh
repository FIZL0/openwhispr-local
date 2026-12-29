# A --then file for tools/device-test.sh: the home screen in Hex's look on the test iPhone, with real states, and one
# dictation from the keyboard. It downloads Ribbon 1 (0.6 GB).
#   tools/device-test.sh --then THIS
home() { wda launch "$app"; sleep 3; }
back() { wda tap "name == 'BackButton'"; sleep 1; }
home; wda tap "name == 'setupLater'" 5; sleep 1; shot no-models
wda wait "name == 'promptModel'" 5
if wda wait "name == 'tryField'" 2 2>/dev/null; then fail "the test page shows without -testPage"; fi
wda tap "name == 'promptModel'"; sleep 1
wda tap "label == 'Download Ribbon 1'"; sleep 8; back; shot downloading
wda tap "name == 'promptModel'"
wda wait "name == 'status ribbon-1' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" 1500
home; shot speech-ready
for row in openMeetings openRecent openSettings openDebug; do wda tap "name == '$row'"; sleep 1; shot "$row"; back; done
wda tap "name == 'openMeetings'"; wda tap "name == 'startMeeting'"
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 3 2>/dev/null || true
wda wait "name == 'meetingElapsed'" 20; back; shot meeting
wda wait "label CONTAINS 'Recording a meeting'" 5
wda tap "name == 'openMeetings'"; wda tap "name == 'endMeeting'"; sleep 3

say "a dictation"
open_app -testInput "$input"; sleep 1; shot test-page
wda tap "name == 'openDebug'"; wda tap "label == 'Start session'"
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 3 2>/dev/null || true
sleep 3; back
wda tap "name == 'tryField'"; use_keyboard; sleep 1
wda key Dictate; sleep 8; shot dictating
wda key Done; sleep 12; shot dictated
text=$(wda text "name == 'tryField'")
say "inserted: $text"
case $text in ''|'Test field') fail "nothing was inserted" ;; esac
