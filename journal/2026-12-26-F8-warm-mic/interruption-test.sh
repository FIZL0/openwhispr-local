A=$out/app-log.txt
count() { app_log; grep -c -F -- "$1" "$A" || true; }
safari() { ui launch com.apple.mobilesafari; sleep 2; }
field() { wda tap "name == 'TabBarItemTitle' OR label == 'Address' OR name == 'Address'" 10; sleep 1; }
timer() { ui launch com.apple.mobiletimer; sleep 1; wda tap "name == 'Timers' AND type == 'XCUIElementTypeButton'" 5; sleep 1; ui tap 1010 1464; T=$SECONDS; sleep 1; shot timer-$1; }
ring() { while [ $((SECONDS - T)) -lt $((178 + $1)) ]; do sleep 1; done; }
start() { open_app "$@"; sleep 1; wda tap "label == 'Debug'"; wda tap "label == 'Start session'"; wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 3 2>/dev/null || true; sleep 2; }
say "downloading Ribbon 1"
open_app; wda tap "name == 'openSettings'"; wda tap "label BEGINSWITH 'Models'"
wda tap "label == 'Download Ribbon 1'" 5
wda wait "name BEGINSWITH 'status ribbon' AND (value CONTAINS 'downloaded' OR label CONTAINS 'downloaded')" 900
round() {  # NAME ARGS…: a timer rings in a recording, is stopped, and the next dictation needs no app
  local n=$1 b r; shift
  say "a timer rings in a recording: $n"
  timer $n; ring -70; start "$@"; safari; field; use_keyboard; ring -14; wda key Raw; ring 8; shot $n-ringing
  b=$(count 'should resume'); ui tap 1033 175; sleep 6; shot $n-stopped; app_log; tail -12 "$A"
  [ "$(count 'should resume')" -gt "$b" ] || fail "the interruption never ended"
  tail -3 "$A" | grep -q 'session ready' || fail "the session did not start again"
  say "a dictation after it, without the app"
  r=$(count recorded); b=$(count 'session ready')
  safari; field; use_keyboard; wda key Raw; sleep 19; wda key Stop; sleep 4; shot $n-after; app_log; tail -5 "$A"
  [ "$(count recorded)" -gt "$r" ] || fail "nothing was recorded after the interruption"
  [ "$(count 'session ready')" = $((b+1)) ] || fail "the session was opened again"
}
round wav -testInput "$input"
round mic
