# A --then file for tools/device-test.sh. Real microphone, the app in the background all the time after "Start session":
# a Clock timer rings for 10, 60 and 180 s while the Session is idle, then once in a recording. Each time the Session
# must be ready again without the app being opened, and the next recording must hold sound.
# ROUNDS picks some of them, as in ROUNDS=recording. Clock's wheels must be at 8 sec.
A=$out/app-log.txt
count() { app_log; grep -c -F -- "$1" "$A" || true; }
safari() { ui launch com.apple.mobilesafari; sleep 2; }
field() { wda tap "name == 'TabBarItemTitle' OR label == 'Address' OR name == 'Address'" 10; sleep 1; }
timer() {  # NAME: start the timer Clock's wheels are at (8 sec, left by F5); leaves Clock on screen
  wda launch com.apple.mobiletimer
  sleep 2
  wda tap "name == 'Timers' AND type == 'XCUIElementTypeButton'" 5
  sleep 1
  ui tap 1010 1464
  sleep 1
  shot "timer-$1"
}
began() {  # COUNT SECS: wait until the log has more than COUNT interruptions
  local end=$((SECONDS + $2))
  until [ "$(count 'interruption began')" -gt "$1" ]; do
    [ $SECONDS -lt $end ] || fail "the timer never took the microphone"
    sleep 1
  done
}
stop_ringing() {  # NAME: stop the timer, then the Session must be ready again by itself
  local ready
  ready=$(count 'session ready')
  shot "$1-ringing"
  ui tap 1022 165
  sleep 8
  shot "$1-stopped"
  app_log
  tail -8 "$A"
  [ "$(count 'session ready')" -gt "$ready" ] || fail "$1: the session did not start again in the background"
}
dictate() {  # NAME: a recording from the keyboard, the app not opened
  local recorded ready
  recorded=$(count recorded)
  ready=$(count 'session ready')
  safari; field; use_keyboard
  wda key Raw; wda key Dictate; sleep 10; wda key Stop; sleep 4
  shot "$1-dictated"
  app_log
  tail -5 "$A"
  [ "$(count recorded)" -gt "$recorded" ] || fail "$1: nothing was recorded after the interruption"
  [ "$(count 'session ready')" = $((ready + 1)) ] || fail "$1: the session was opened again"
}

say "downloading Ribbon 1"
open_app; wda tap "name == 'openSettings'"; wda tap "label BEGINSWITH 'Models'"
wda tap "label == 'Download Ribbon 1'" 5
wda wait "name BEGINSWITH 'status ribbon' AND (value CONTAINS 'downloaded' OR label CONTAINS 'downloaded')" 900
open_app; sleep 1
wda tap "label == 'Debug'"; wda tap "label == 'Start session'"
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 3 2>/dev/null || true
sleep 3

for round in ${ROUNDS:-10 60 180 recording}; do
  before=$(count 'interruption began')
  if [ "$round" = recording ]; then
    say "a timer rings in a recording"
    recordings=$(count 'session recording')
    safari; field; use_keyboard; wda key Raw; wda key Dictate
    sleep 2
    [ "$(count 'session recording')" -gt "$recordings" ] || fail "no recording began"
    timer recording  # the recording goes on while Clock is on screen
    began "$before" 30
    sleep 10
    app_log
    grep -A1 'interruption began' "$A" | tail -1 | grep -q 'session transcribing' ||
      fail "the timer did not ring in the recording"
  else
    say "a timer rings for $round s while the session is idle"
    timer "idle$round"
    began "$before" 30
    sleep "$round"
  fi
  stop_ringing "$round"
  dictate "$round"
done
