# For tools/device-test.sh --then: how long the text takes after Stop with "Clean up while I talk" on and off, for about
# 15, 60 and 160 s of the same speech, and the texts. Build first with the wav, then run without building (it is long):
#   OWL_TEST_WAV=talk.wav ios/build.sh --device
#   tools/device-test.sh --no-build --then journal/2026-12-28-F18-clean-up-while-talking/iphone.sh
# MARKS are the starts of talk.wav's long silences (make-wav.py prints them), each 4 s: Stop has to land in one.
# LAG: the seconds of sound that go by while WebDriverAgent finds the keys Dictate and Stop, on top of the sleep (7.1 to
# 8.2 measured), less the 1.5 s that Stop should come after the start of the silence. The log's "recorded" line checks it.
A=$out/app-log.txt
count() { app_log; grep -c -F -- "$1" "$A" || true; }
# Safari afresh, so its address field is empty.
field() { wda launch com.apple.mobilesafari; sleep 2; wda tap "name == 'TabBarItemTitle' OR label == 'Address' OR name == 'Address'" 10; sleep 1; }
field_text() { wda text "type == 'XCUIElementTypeTextField' AND (name == 'URL' OR label == 'Address' OR name == 'TabBarItemTitle')" 5 | tee "$out/text-$1.txt"; }
download() {  # NAME ID; nothing to do when an earlier --keep run left it there
  if wda seen "name == 'status $2' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" 3 2>/dev/null; then return; fi
  wda tap "label == 'Download $1'" 5
  wda wait "name == 'status $2' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" 1800
}
setting() {  # on or off; the session goes on meanwhile
  ui launch "$app"; sleep 1
  wda tap "name == 'openSettings'" 3 2>/dev/null || { wda tap "name == 'BackButton'" 5; sleep 1; wda tap "name == 'openSettings'"; }
  sleep 1; wda "$1" "type == 'XCUIElementTypeSwitch' AND name == 'cleansWhileTalking'"; sleep 1; shot "setting-$1"
  wda tap "name == 'BackButton'" 5
}
dictate() {  # NAME SECS
  local n; n=$(count '| text ')
  field; use_keyboard; wda key Polished
  wda key Dictate; sleep "$(python3 -c "print($2 - ${LAG:-6})")"; wda key Stop
  for _ in $(seq 40); do [ "$(count '| text ')" -le "$n" ] || break; sleep 1; done
  [ "$(count '| text ')" -gt "$n" ] || fail "no dictation: $1"
  sleep 2; field_text "$1"
  say "$1: $(grep -F '| text ' "$A" | tail -1)"
}

say "downloading the models"
open_app; wda tap "name == 'openSettings'"; sleep 1; wda tap "label BEGINSWITH 'Models'"; sleep 1
download 'Ribbon 1' ribbon-1
download 'Text Edit 2B' openwhispr-text-edit-2b-v1-q4_k_m

say "a session"
open_app -testInput test-input.wav; sleep 1; wda tap "label == 'Debug'"; wda tap "label == 'Start session'"
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 3 2>/dev/null || true
wait_log 'Ribbon 1 loaded' 120
for round in ${ROUNDS:-1 2}; do
  for mode in on off; do
    setting $mode
    for mark in ${MARKS:-14.3 58.9 160.8}; do dictate "$mode-${mark%.*}-$round" "$mark"; done
  done
done

say "a recording discarded in its second stretch"
setting on; field; use_keyboard; wda key Polished
wda key Dictate; sleep 8; wda key Discard; sleep 4; shot discarded
[ -z "$(field_text discarded)" ] || [ "$(cat "$out/text-discarded.txt")" = Address ] || say "the field after Discard: $(cat "$out/text-discarded.txt")"
app_log; cat "$A"
