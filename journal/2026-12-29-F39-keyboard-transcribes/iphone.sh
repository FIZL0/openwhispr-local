# tools/device-test.sh --keep --no-build --then THIS: Ribbon 1 in the dictation keyboard, with the app closed (F39).
# Build first with a wav of 4.5 min: OWL_TEST_WAV=long.wav ios/build.sh --device
. "$root/journal/2026-12-28-F38-keyboard-records/helpers.sh"
udid=${IFIZBOX_15_UDID:-00008130-0018450C3661001C}
heard='Diff means comparing what is net new'
note_text() { wda text "type == 'XCUIElementTypeTextView'"; }
count() { { note_text | grep -o 'Diff means' || true; } | wc -l; }  # Notes opens the same note again: count the texts in it
grew() { [ "$(count)" -gt "$before" ] || fail "no new text in the field"; }
speech() { { grep -aE 'OpenWhisprLocal.*speech' "$out/syslog.log" || true; } | tail -"${1:-3}"; }
wav() { open_app -testKeyboardInput "$1"; sleep 1; wda stop $app; sleep 7; }  # the keyboard's microphone from here on
raw() { wda seen 'Mode: Raw' 2 2>/dev/null || { wda key 'Mode: Polished'; sleep 1; wda key Raw; sleep 1; }; }
clean_note() { notes; wda tap "label == 'New note'" 3 2>/dev/null || true; sleep 2; focus; use_keyboard "${1:-Raw}"; }
sessions() { app_log; grep -c 'session ready' "$out/app-log.txt" || true; }
# iOS may start an app's process by itself: said, not failed. What counts: the app had no session and never came up.
in_place() {
  [ "$(front)" = com.apple.mobilenotes ] || fail "Notes is not in front"
  [ "$(sessions)" = "$had" ] || fail "the app had a session"
  if ios15 ps 2>/dev/null | grep '"OpenWhisprLocal"'; then say "a process of the app is there, with no session"; ios15 kill "$app" >/dev/null 2>&1 || true; fi
}

say "Ribbon 1 and the microphone"
wda launch "$app"; wda tap "name == 'setupLater'" 5 2>/dev/null || true
open_app; wda tap "name == 'openSettings'"; sleep 1; wda tap "label BEGINSWITH 'Models'"; sleep 1
if wda wait "label == 'Download Ribbon 1'" 4 2>/dev/null; then
  wda tap "label == 'Download Ribbon 1'"
  wda wait "name == 'status ribbon-1' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" 900
fi
open_app; wda tap "label == 'Debug'"; wda tap "label == 'Start session'"
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 4 2>/dev/null || true
sleep 2; wav "$input"; had=$(sessions)
pymobiledevice3 syslog live --udid "$udid" -pn OpenWhisprLocalKeyboard --label --out "$out/syslog.log" >/dev/null 2>"$out/syslog-err.log" &
syslog=$!

if [ -n "${ONLY_CANCEL:-}" ]; then  # with F34's Cancel: ONLY_CANCEL=1
  say "Cancel while the text waits for the first load"
  clean_note Polished; before=$(count); wda key 'Mode: Polished'; sleep 1; wda key Raw
  # By position: WebDriverAgent takes longer to find them than the load takes. Dictate, Done, the X.
  ui tap 978 2097; sleep 1.5; ui tap 1035 2097; sleep 0.3; shot 79-waits; ui tap 96 2097; shot 80-cancelled
  sleep 14; [ "$(count)" = "$before" ] || fail "inserted after Cancel"
  [ "$(files | grep -c .)" = 1 ] || fail "the recording is not kept"
  say "the next take"
  wda key Dictate; wda seen Discard 5; sleep 5; wda key Done; sleep 2; shot 81-next; in_place; grew; speech 5
  [ "$(files | grep -c .)" = 1 ] || fail "not just the cancelled recording is left"
  kill $syslog 2>/dev/null || true; wait $syslog 2>/dev/null || true
  return 0
fi

say "the first load, and a take that waits for it"
clean_note Polished; app_closed; raw; shot 10-getting-ready
wda key Dictate; wda seen Discard 5; sleep 3; wda key Done; sleep 0.5; shot 11-waits
sleep 14; shot 12-first; say "first: $(note_text)"; speech 5; in_place

say "a whole take, Ribbon 1 loaded"
clean_note; before=$(count); wda key Dictate; wda seen Discard 5; sleep 18; wda key Done; sleep 1.5; shot 20-text; in_place; grew
text=$(note_text); say "text: $text"; speech
case $text in *"$heard"*) ;; *) fail "the text is not in the field" ;; esac
[ -z "$(files)" ] || fail "the recording is still there"

say "Home in the middle, back at once: the text comes"
clean_note; before=$(count); wda key Dictate; wda seen Discard 5; sleep 6; ui home; sleep 4
notes; focus; sleep 1; shot 30-back; sleep 2; grew

say "Home in the middle, back after a minute: the text is in Recent"
clean_note; before=$(count); wda key Dictate; wda seen Discard 5; sleep 6; ui home; sleep 60
notes; focus; sleep 1; shot 40-late; sleep 3; [ "$(count)" = "$before" ] || fail "inserted late"
[ -z "$(files)" ] || fail "the recording is still there"
open_app; wda tap "name == 'openRecent'"; sleep 1; shot 41-recent; wda wait "label CONTAINS 'Diff means'" 5
wda stop $app; sleep 7

say "4.5 minutes"
wav test-input.wav; clean_note; before=$(count); wda key Dictate; wda seen Discard 5; sleep 240; shot 50-long-recording; sleep 25; wda key Done; sleep 12; shot 51-long
in_place; say "long: $before, then $(count)"; speech
[ "$(count)" -ge $((before + 14)) ] || fail "too little text"

say "the real microphone"
wav ''; clean_note; wda key Dictate; wda seen Discard 5; sleep 4; wda key Done; sleep 1.5; shot 60-microphone; in_place; speech

say "Polished still opens the app"
clean_note; wda key 'Mode: Raw'; sleep 1; wda key Polished; sleep 1; wda key Dictate; tap_if Open; sleep 4; shot 70-polished
ios15 ps 2>/dev/null | grep -q '"OpenWhisprLocal"' || fail "the app was not opened"
kill $syslog 2>/dev/null || true
wait $syslog 2>/dev/null || true
grep -aE 'OpenWhisprLocal.*speech' "$out/syslog.log" > "$out/speech.log"; cat "$out/speech.log"
