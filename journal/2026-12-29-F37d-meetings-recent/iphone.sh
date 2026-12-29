# A --then file for tools/device-test.sh: a short meeting in the new look on the Test iPhone, from the test input, then a
# recording kept in Recent, tried again, copied and deleted. It downloads Ribbon 1 and Speaker labels.
#   tools/device-test.sh --then THIS
up() { ui swipe 589 1900 589 900 0.4; sleep 1; }
back() { wda tap "name == 'BackButton'"; sleep 1; }
installed() { wda wait "name == 'status $1' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" "$2"; }
allow() { wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 3 2>/dev/null || true; }

say "the models"
open_app; wda tap "name == 'openSettings'"; wda tap "label BEGINSWITH 'Models'"; sleep 1
wda tap "label == 'Download Ribbon 1'" 5; installed ribbon-1 1500
up; wda tap "label == 'Download Speaker labels'" 5; installed speaker-labels 400

say "a meeting"
open_app -testInput "$input"; wda tap "name == 'openMeetings'"; sleep 1; shot empty
wda wait "label CONTAINS 'No meetings yet'" 5
wda tap "name == 'startMeeting'"; allow
wda wait "name == 'meetingElapsed'" 20; sleep 6; shot recording
[ "$(wda text "name == 'meetingState'")" = Recording ] || fail "it does not say Recording"
sleep 14; wda tap "name == 'endMeeting'"; sleep 1; shot transcribing
wait_log 'speakers in' 180; sleep 2; shot listed
wda tap "name == 'meeting 1'"; sleep 1; shot opened
wda wait "label CONTAINS 'the old code'" 10

say "a title, and a name for the speaker"
wda tap "name == 'meetingTitle'"; sleep 1; wda set "name == 'meetingTitle'" ' launch'; shot title; wda key Done; sleep 1
case $(wda text "name == 'meetingTitle'") in *launch*) ;; *) fail "the title is not changed" ;; esac
wda tap "name == 'speaker 1'"; sleep 1
wda set "type == 'XCUIElementTypeTextField' AND placeholderValue == 'Name'" 'Maya'; wda tap "label == 'Save'"; sleep 1; shot named
wda wait "label == 'Maya'" 5

say "export"
wda tap "name == 'exportMeeting'"; sleep 1; wda tap "label == 'Markdown'"; sleep 3; shot share
wait_log 'exported as markdown' 10
wda launch "$app"; sleep 2; wda tap "name == 'setupLater'" 2 2>/dev/null || true
wda tap "name == 'openMeetings'"; sleep 1; shot titled
wda wait "label CONTAINS 'launch'" 5

say "delete, by a swipe"
wda swipe "name == 'meeting 1'"; sleep 1; shot swiped
wda tap "label == 'Delete' AND type == 'XCUIElementTypeButton'"; sleep 1; shot deleting
wda tap "label == 'Delete meeting' AND type == 'XCUIElementTypeButton'"
wait_log 'deleted with its recording' 20
wda wait "label CONTAINS 'No meetings yet'" 10

say "Recent: a recording that gave no text, tried again, copied and deleted"
open_app -testInput "$input" -testSpeechHangs; sleep 1
wda tap "name == 'openDebug'"; wda tap "label == 'Start session'"; allow; sleep 3; back
wda tap "name == 'tryField'"; use_keyboard; sleep 1
wda key Dictate; sleep 8; wda key Done
wait_log 'error transcriptionFailed' 150
open_app; wda tap "name == 'openRecent'"; sleep 1; shot recent-recording
wda tap "name == 'retryRecording'"; wda wait "name == 'copyRecent'" 60; sleep 1; shot recent-text
wda tap "name == 'copyRecent'"; wda wait "label == 'Copied'" 5; shot recent-copied
wda tap "name == 'deleteRecent'"; sleep 1; shot recent-deleting; ui source >"$out/recent-deleting.xml"
wda tap "type == 'XCUIElementTypeButton' AND label == 'Delete' AND name != 'deleteRecent'"; sleep 1
wda wait "label CONTAINS 'No recent dictations'" 5; shot recent-empty
