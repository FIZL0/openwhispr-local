# For tools/device-test.sh --then: a memory warning, and too little memory, while Ribbon 1 gets ready.
#   tools/device-test.sh --then journal/2026-12-28-T12-low-memory-while-getting-ready/iphone.sh
# An app closed in the middle of the first load has to do that whole load again (F27), so one download serves several
# openings. "Too little" is real: the app fills its own memory (-testFreeMemory MB).
udid=${IFIZBOX_15_UDID:-00008130-0018450C3661001C}
A=$out/app-log.txt
count() { app_log; grep -c -F -- "$1" "$A" || true; }
wait_count() {  # TEXT N SECS: until the log has N lines with TEXT
  local end=$((SECONDS + $3))
  until [ "$(count "$1")" -ge "$2" ]; do [ $SECONDS -lt $end ] || fail "not $2 times in the log: $1"; sleep 1; done
}
warn() { pymobiledevice3 notification post --udid "$udid" com.ryha.openwhisprlocal.test.memory-warning; }
warned_during_load() {  # N: the last warning came while Ribbon 1 was still loading, before it was ready the Nth time
  wait_count 'Ribbon 1 is ready' "$1" 30
  awk -v n="$1" '/Ribbon 1 still loading/ { w = NR } /Ribbon 1 is ready/ { if (++r == n) exit !(w > last); last = NR }' "$A" ||
    fail "the warning did not come during the load"
}
dropped() {  # [FILLED]: a second warning, whose log line says what is in use once Ribbon 1 has left memory
  sleep 4; warn; sleep 2; app_log
  local mb; mb=$(grep -F 'Ribbon 1 not loaded, memory' "$A" | tail -1 | sed 's/.*memory \([0-9]*\) MB,.*/\1/')
  # With FILLED MB of test memory still there, it is also the same app: iOS did not end it.
  [ -n "$mb" ] && [ "$mb" -ge "${1:-0}" ] && [ "$mb" -lt $((${1:-0} + 300)) ] || fail "Ribbon 1 did not leave memory, or the app was ended: ${mb:-no line} MB"
}
# WebDriverAgent ends now and then: `ui` starts it again.
filled() { app_log; grep -F 'test: filled' "$A" | tail -1 | sed 's/.*filled \([0-9]*\) MB.*/\1/'; }
real_warning() { [ "$(count 'memory warning')" -gt "$1" ] || fail "iOS sent no memory warning of its own"; }  # COUNT before
fresh() { ui up; open_app "$@"; }
awake() { ui launch "$app"; sleep 1; }  # brings the app back as it was
models() { wda tap "name == 'openSettings'"; sleep 1; wda tap "label BEGINSWITH 'Models'"; sleep 1; }
delete() { wda tap "label == 'Delete Ribbon 1'" 30; wda tap "type == 'XCUIElementTypeButton' AND label == 'Delete'" 5; sleep 2; }
download_and_close() {  # closes the app as soon as Ribbon 1 starts to get ready
  local end=$((SECONDS + 1200))
  wda tap "label == 'Download Ribbon 1'" 5
  # WebDriverAgent sometimes ends during a long download: start it again and bring the app back.
  until wda wait "name == 'status ribbon-1' AND (label CONTAINS 'Getting ready' OR label CONTAINS 'downloaded')" 10 2>/dev/null; do
    [ $SECONDS -lt $end ] || fail "Ribbon 1 was not downloaded"
    wda wait "name == 'status ribbon-1'" 2 >/dev/null 2>&1 || { ui up || true; ui launch "$app" || true; sleep 2; }
  done
  wda stop "$app"
}
start_session() {
  wda tap "label == 'Debug'"; wda tap "label == 'Start session'"
  wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 3 2>/dev/null || true
}
dictate() {  # NAME: one dictation, whose text has to come within 40 s of the stop
  local n; n=$(count 'dictation raw')
  ui launch com.apple.mobilesafari; sleep 2
  wda tap "name == 'TabBarItemTitle' OR label == 'Address' OR name == 'Address'" 10; sleep 1
  use_keyboard; wda key Raw; wda key Dictate; sleep 18; wda key Stop
  wait_count 'dictation raw' $((n + 1)) 40
  sleep 2; shot "$1"
}

fresh -testInput "$input"; sleep 1; models; download_and_close
ready=$(count 'Ribbon 1 is ready')
[ "$ready" = 0 ] || fail "it was ready before it was closed"

say "1. too little memory to get ready"
fresh -testFreeMemory 900
wait_count 'Ribbon 1 not made ready: NoRoom' 1 20
awake; models; shot 1-too-little-memory
[ "$(count 'Ribbon 1 is ready')" = 0 ] || fail "made ready with too little memory"

say "2. the next opening gets it ready, with a memory warning during the load, then a session within the minute"
fresh -testInput "$input"; warn; warned_during_load 1; dropped
awake; start_session; dictate 2-after-warning

say "3. a session that waits for the same load, and a warning"
fresh -testInput "$input"; sleep 1; models; delete; download_and_close
fresh -testInput "$input"; start_session; warn; warned_during_load 2; dropped
dictate 3-session-and-warning

say "4. a dictation with too little memory to load ahead"
fresh -testInput "$input"; sleep 1; models; delete; download_and_close
fresh -testInput "$input" -testFreeMemory 900
wait_count 'Ribbon 1 not made ready: NoRoom' 2 20
warnings=$(count 'memory warning')
awake; start_session; dictate 4-dictation-with-little-memory
real_warning "$warnings"; dropped "$(filled)"

say "5. only just enough memory to get ready"
fresh -testInput "$input"; sleep 1; models; delete; download_and_close
warnings=$(count 'memory warning')
fresh -testFreeMemory 1020
wait_count 'Ribbon 1 is ready' 3 40
real_warning "$warnings"; dropped "$(filled)"
awake; models; shot 5-just-enough
app_log; cat "$A"
