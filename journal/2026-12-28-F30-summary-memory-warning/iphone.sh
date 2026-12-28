# For tools/device-test.sh --then: a memory warning while a meeting's summary is written. It stops, waits a minute, and
# is written after all. Build first with the wav of two speakers, then run without building:
#   python3 journal/2026-12-26-F6-meeting-summary/make-wav.py ...   (its header says how)
#   OWL_TEST_WAV=two-speakers.wav ios/build.sh --device
#   tools/device-test.sh --no-build --then journal/2026-12-28-F30-summary-memory-warning/iphone.sh
udid=${IFIZBOX_15_UDID:-00008130-0018450C3661001C}
A=$out/app-log.txt
up() { ui swipe 589 1900 589 900 0.4; sleep 1; }
installed() { wda wait "name == 'status $1' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" "$2"; }
get() {  # get TITLE ID SECS
  if installed "$2" 2 2>/dev/null; then return; fi
  wda tap "label == 'Download $1'" 5
  local end=$((SECONDS + $3))
  # WebDriverAgent sometimes ends during a long download: start it again and bring the app back.
  until installed "$2" 10 2>/dev/null; do
    [ "$SECONDS" -lt "$end" ] || fail "$1 was not downloaded"
    wda wait "name == 'status $2'" 2 >/dev/null 2>&1 || { ui up || true; ui launch "$app" || true; sleep 2; }
  done
}
say "downloading the models"
open_app; wda tap "name == 'openSettings'"; wda tap "label BEGINSWITH 'Models'"; sleep 1
get 'Ribbon 1' ribbon-1 900
up; get 'Speaker labels' speaker-labels 300
up; get 'Qwen 3.5 2B' 'qwen3.5-2b-q4_k_m' 1200

say "a meeting"
open_app -testInput test-input.wav; wda tap "name == 'openMeetings'"; wda tap "name == 'startMeeting'"
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 3 2>/dev/null || true
wda wait "name == 'meetingElapsed'" 20
sleep "${MEETING_SECS:-150}"
ui launch "$app"; sleep 1  # also starts WebDriverAgent again when it has ended
wda tap "name == 'endMeeting'"
wait_log ': 2 speakers in' 120
# The summary takes about 17 s from here on.
sleep 4
say "the memory warning"
pymobiledevice3 notification post --udid "$udid" com.ryha.openwhisprlocal.test.memory-warning
wait_log 'the summary waits after a memory warning' 20
shot waiting
wait_log 'the summary goes on' 90
wait_log 'summary by' 120
sleep 1; wda tap "label CONTAINS '2:'" 5 || true
sleep 1; shot summary
app_log; cat "$A"
