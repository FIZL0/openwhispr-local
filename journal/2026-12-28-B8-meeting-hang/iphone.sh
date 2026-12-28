# A --then file for tools/device-test.sh: a meeting whose first transcription never returns (-testSpeechHangs).
#   tools/device-test.sh --then journal/2026-12-28-B8-meeting-hang/iphone.sh
say "downloading Ribbon 1"
open_app; wda tap "name == 'openSettings'"; sleep 1; wda tap "label BEGINSWITH 'Models'"; sleep 1
if wda wait "label == 'Download Ribbon 1'" 4 2>/dev/null; then
  wda tap "label == 'Download Ribbon 1'"
  wda wait "name == 'status ribbon-1' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" 900
fi

say "a meeting of about 45 s"
open_app -testInput "$input" -testSpeechHangs; wda tap "name == 'openMeetings'"; wda tap "name == 'startMeeting'"
wda wait "name == 'meetingElapsed'" 20; say "started at $(date +%T)"
sleep 40
wda tap "name == 'endMeeting'"; say "ended at $(date +%T)"
wait_log 'meeting: Ribbon 1 took too long' 120; say "let go of at $(date +%T)"
wait_log 'could not transcribe 0.0 to' 60
wait_log ': transcribed' 60; say "transcribed at $(date +%T)"
wda tap "type == 'XCUIElementTypeButton' AND label CONTAINS '0:4'" 5 || true
sleep 1; shot meeting; ui swipe 589 1900 589 900 0.4; sleep 1; shot meeting-2
