# For tools/device-test.sh --then: two meetings, where the first search for speakers and the first request to the Summary
# model never return (-testFinishHangs). Both are let go of, the second meeting is finished, and the first one's summary
# is written on a tap. It takes about 15 minutes, 12 of them the app's own limits.
#   tools/device-test.sh --then journal/2026-12-28-B9-meeting-finish-hang/iphone.sh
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
record() {  # record SECS
  wda tap "name == 'startMeeting'"
  wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 3 2>/dev/null || true
  wda wait "name == 'meetingElapsed'" 20
  sleep "$1"
  wda tap "name == 'endMeeting'"
}
awaited() {  # awaited TEXT SECS [TIMES]: until the log has TEXT so many times; keeps the app in front meanwhile
  local end=$((SECONDS + $2))
  until app_log; [ "$(cat "$out"/*.txt 2>/dev/null | grep -cF -- "$1")" -ge "${3:-1}" ]; do
    [ "$SECONDS" -lt "$end" ] || fail "the log never said: $1"
    ui launch "$app" >/dev/null 2>&1 || true
    sleep 15
  done
}
say "downloading the models"
open_app; wda tap "name == 'openSettings'"; wda tap "label BEGINSWITH 'Models'"; sleep 1
get 'Ribbon 1' ribbon-1 900
up; get 'Speaker labels' speaker-labels 300
up; get 'Qwen 3.5 2B' 'qwen3.5-2b-q4_k_m' 1200

say "two meetings"
open_app -testInput "$input" -testFinishHangs; wda tap "name == 'openMeetings'"
record 35; sleep 3; record 25
say "both ended at $(date +%T)"
awaited 'speakers not found: DeadlineExceeded' 260
say "the speakers were let go of at $(date +%T)"; shot summary-step
awaited 'no summary: DeadlineExceeded' 760
say "the summary was let go of at $(date +%T)"
awaited 'summary by' 180
say "the second meeting was finished at $(date +%T)"; shot meetings

say "the first meeting's summary, on a tap"
wda tap "type == 'XCUIElementTypeButton' AND label CONTAINS '0:3'"; sleep 1; shot not-written
wda tap "label == 'Write the summary'"
awaited 'summary by' 180 2
sleep 1; shot written
cat "$out/app-log.txt"
