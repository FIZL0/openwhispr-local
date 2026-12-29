# tools/device-test.sh --no-build --then THIS: a take that ends while Ribbon 1 loads for the first time (B13a).
# Build first with the speech of said.txt (piper-tts, en_US-lessac-medium, 1.3 s quiet after each line, 16 kHz):
#   OWL_TEST_WAV=said.wav ios/build.sh --device
# Without --keep: Ribbon 1 must not be there yet when the script types with the keyboard, or that starts the load.
. "$root/journal/2026-12-28-F38-keyboard-records/helpers.sh"
udid=${IFIZBOX_15_UDID:-00008130-0018450C3661001C}
# An empty note says "Note" itself.
note_text() { local t; t=$(wda text "type == 'XCUIElementTypeTextView'" || { sleep 3; wda text "type == 'XCUIElementTypeTextView'"; }); [ "$t" = Note ] || printf '%s\n' "$t"; }
speech() { { grep -aE '\[OpenWhisprLocal\]\[speech\]' "$out/syslog.log" || true; } | tail -"${1:-3}"; }
clean_note() { wda launch com.apple.mobilenotes; sleep 2; wda tap "label == 'Done'" 2 2>/dev/null || true; wda tap "label == 'New note'" 5 2>/dev/null || wda tap "label == 'New Note'" 3; sleep 2; focus; }
no_app() { ios15 kill "$app" >/dev/null 2>&1 || true; sleep 1; app_closed; }
raw_mode() { wda seen 'Mode: Raw' 2 2>/dev/null || { wda key 'Mode: Polished'; sleep 1; wda key Raw; sleep 1; }; }
polished_mode() { wda seen 'Mode: Polished' 2 2>/dev/null || { wda key 'Mode: Raw'; sleep 1; wda key Polished; sleep 1; }; }

pymobiledevice3 syslog live --udid "$udid" -pn OpenWhisprLocalKeyboard --label --out "$out/syslog.log" >/dev/null 2>"$out/syslog-err.log" &
syslog=$!

say "Raw, while there is no Ribbon 1 yet"
open_app; wda tap "name == 'tryField'"; use_keyboard Mode; raw_mode
pick_keyboard English  # Notes opens with the last one, and the load must not start before the take

say "Ribbon 1 and the microphone"
wda launch "$app"; wda tap "name == 'setupLater'" 5 2>/dev/null || true
open_app; wda tap "name == 'openSettings'"; sleep 1; wda tap "label BEGINSWITH 'Models'"; sleep 1
wda tap "label == 'Download Ribbon 1'"
wda wait "name == 'status ribbon-1' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" 900
open_app; wda tap "label == 'Debug'"; wda tap "label == 'Start session'"
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 4 2>/dev/null || true
sleep 2; open_app -testKeyboardInput test-input.wav; sleep 1; wda stop "$app"; sleep 7

say "a take during the first load"
clean_note; no_app
# By position: WebDriverAgent takes longer to find them than the load takes. Dictate, then Done in the same place.
pick_keyboard 'OpenWhispr Local'; date '+%T.%N keyboard picked'; sleep 0.5
ui tap 1035 2097; sleep 3.5; ui tap 1035 2097; date '+%T.%N Done'
sleep 0.5; shot 12-after-done; date '+%T.%N first picture'; shot 13-after-done; date '+%T.%N second picture'
say "after Done: '$(note_text)'"; date '+%T.%N field read'
sleep 14; shot 14-later; say "later: '$(note_text)'"; speech 6; no_app

say "the next take"
wda key Dictate; wda seen Discard 5; sleep 4; wda key Done; sleep 4; shot 20-next; say "text: '$(note_text)'"; speech 3

if [ -n "${TRANSCRIPTS:-}" ]; then
  say "Apple's transcripts, Ribbon 1 held back"
  open_app -testKeyboardSpeech apple; sleep 1; wda stop "$app"; sleep 7
  clean_note; use_keyboard Mode; raw_mode
  wda key Dictate; wda seen Discard 5; sleep "$TRANSCRIPTS"; wda key Done; sleep 6; shot 30-raw; say "Raw: '$(note_text)'"; speech 3
  clean_note; use_keyboard Mode; polished_mode
  wda key Dictate; wda seen Discard 5; sleep "$TRANSCRIPTS"; wda key Done; sleep 10; shot 31-polished; say "Polished: '$(note_text)'"; speech 4
fi
kill $syslog 2>/dev/null || true
wait $syslog 2>/dev/null || true
grep -aE '\[OpenWhisprLocal\]\[speech\]' "$out/syslog.log" > "$out/speech.log" || say "the iPhone sent no log"; cat "$out/speech.log"
