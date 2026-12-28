# A --then file for tools/device-test.sh: the home screen as the person sees it, with something missing and with all set
# up. It downloads Ribbon 1 and Text Edit 2B (1.8 GB).
#   tools/device-test.sh --then THIS
home() { wda launch "$app"; sleep 3; }
ready() { wda wait "name == 'status $1' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" 1500; }

home; shot no-models
wda wait "name == 'promptModel'" 5
if wda wait "name == 'promptKeyboard'" 2 2>/dev/null; then fail "asks for the keyboard, which is set up"; fi
if wda wait "name == 'tryField'" 2 2>/dev/null; then fail "the test page shows without -testPage"; fi
wda tap "name == 'promptModel'"; sleep 1
wda tap "label == 'Download Ribbon 1'"; sleep 8
wda tap "name == 'BackButton'"; sleep 1; shot downloading
wda tap "name == 'promptModel'"; ready ribbon-1
wda tap "name == 'BackButton'"; sleep 1; shot no-cleanup-model
wda tap "name == 'promptModel'"; sleep 1
wda tap "label == 'Download Text Edit 2B'"; ready openwhispr-text-edit-2b-v1-q4_k_m
home; shot all-set-up
for gone in promptModel promptKeyboard; do
  if wda wait "name == '$gone'" 2 2>/dev/null; then fail "$gone shows with all set up"; fi
done
for row in openSettings openMeetings openRecent openDebug; do
  wda tap "name == '$row'"; sleep 1; shot "$row"; wda tap "name == 'BackButton'"; sleep 1
done
wda tap "name == 'openDebug'"; wda tap "label == 'Start session'"
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 3 2>/dev/null || true
sleep 3; wda tap "name == 'BackButton'"; sleep 1; shot microphone-on
wda tap "name == 'openDebug'"; wda tap "label == 'End session'"
wda tap "name == 'BackButton'"; wda tap "name == 'openMeetings'"; wda tap "name == 'startMeeting'"
wda wait "name == 'meetingElapsed'" 20; wda tap "name == 'BackButton'"; sleep 1; shot meeting
wda wait "label CONTAINS 'Recording a meeting'" 5
wda tap "name == 'openMeetings'"; wda tap "name == 'endMeeting'"; sleep 3

say "nothing set up: the keyboard off, and all data gone"
wda stop com.apple.Preferences; ui open "App-prefs:$app"; sleep 2; wda tap "name == 'KEYBOARDS'"
wda off "type == 'XCUIElementTypeSwitch' AND name == '$app.keyboard'"; sleep 2
wda launch "$app" -testReset; sleep 3
shot nothing-set-up
wda wait "name == 'promptKeyboard'" 5; wda wait "name == 'promptModel'" 5
wda tap "name == 'promptKeyboard'"; sleep 1; shot keyboard-setup
