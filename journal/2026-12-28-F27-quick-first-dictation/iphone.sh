# For tools/device-test.sh --then: the first dictation after a fresh download of Ribbon 1, on any build. With PART=2, on
# builds that get Ribbon 1 ready by themselves, two more fresh downloads: a session started at once, which has to wait
# for the same load, and an app closed in the middle of it.
#   tools/device-test.sh --then journal/2026-12-28-F27-quick-first-dictation/iphone.sh
A=$out/app-log.txt
count() { app_log; grep -c -F -- "$1" "$A" || true; }
field() { ui launch com.apple.mobilesafari; sleep 2; wda tap "name == 'TabBarItemTitle' OR label == 'Address' OR name == 'Address'" 10; sleep 1; }
models() { wda tap "name == 'openSettings'"; sleep 1; wda tap "label BEGINSWITH 'Models'"; sleep 1; }
back() { wda tap "name == 'BackButton'" 5; sleep 1; }
download() {  # ends as soon as the download is checked
  wda tap "label == 'Download Ribbon 1'" 5
  wda wait "name == 'status ribbon-1' AND (label CONTAINS 'Getting ready' OR label CONTAINS 'downloaded')" 1200
}
delete() { wda tap "label == 'Delete Ribbon 1'" 30; wda tap "type == 'XCUIElementTypeButton' AND label == 'Delete'" 5; sleep 2; }
wait_count() {  # TEXT N SECS: until the log has N lines with TEXT
  local end=$((SECONDS + $3))
  until [ "$(count "$1")" -ge "$2" ]; do [ $SECONDS -lt $end ] || fail "not $2 times in the log: $1"; sleep 1; done
}
start_session() {
  wda tap "label == 'Debug'"; wda tap "label == 'Start session'"
  wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 3 2>/dev/null || true
}
dictate() {
  local n; n=$(count 'dictation raw')
  field; use_keyboard; wda key Raw; wda key Dictate; sleep 18; wda key Stop; sleep 5; shot "$1"
  [ "$(count 'dictation raw')" -gt "$n" ] || fail "no dictation: $1"
}

say "a fresh download, then the first session and two dictations"
open_app -testInput "$input"; sleep 1; models
download; shot downloaded
sleep 25; shot 25-s-later
back; back
start_session; wait_log 'Ribbon 1 loaded' 60
dictate first; dictate second

if [ "${PART:-1}" = 2 ]; then
  say "a session started while Ribbon 1 gets ready"
  open_app -testInput "$input"; sleep 1; models; delete; download; shot getting-ready
  back; back; start_session
  # The log's times say whether the session came before the end of that load.
  wait_count 'Ribbon 1 is ready' 2 40; wait_count 'Ribbon 1 loaded' 2 10

  say "the app closed while Ribbon 1 gets ready"
  open_app -testInput "$input"; sleep 1; models; delete; download
  wda stop "$app"; [ "$(count 'Ribbon 1 is ready')" = 2 ] || fail "it was ready before it was closed"
  open_app -testInput "$input"; sleep 1; models; shot reopened
  sleep 20; [ "$(count 'Ribbon 1 is ready')" = 3 ] || fail "not made ready at the next opening"
  open_app -testInput "$input"; sleep 5
  [ "$(count 'Ribbon 1 is ready')" = 3 ] || fail "made ready once more for nothing"
fi
app_log; cat "$A"
