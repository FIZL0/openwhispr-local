# tools/device-test.sh --keep --no-build --then THIS: what the two speech engines write for the reported sentences (B15a).
# Build first with said.txt spoken (piper-tts, en_US-lessac-medium, 1.3 s quiet after each line, 16 kHz):
#   OWL_TEST_WAV=said.wav ios/build.sh --device
# SPEECH_SECONDS is the wav's length. Each take is one Raw and one Polished, from Ribbon 1 and then from Apple.
. "$root/journal/2026-12-28-F38-keyboard-records/helpers.sh"
note_text() { local t; t=$(wda text "type == 'XCUIElementTypeTextView'" || { sleep 3; wda text "type == 'XCUIElementTypeTextView'"; }); [ "$t" = Note ] || printf '%s\n' "$t"; }
clean_note() { wda launch com.apple.mobilenotes; sleep 2; wda tap "label == 'Done'" 2 2>/dev/null || true; wda tap "label == 'New note'" 5 2>/dev/null || wda tap "label == 'New Note'" 3; sleep 2; focus; use_keyboard Mode; }
mode() { wda seen "Mode: $1" 2 2>/dev/null || { wda key "Mode: $2"; sleep 1; wda key "$1"; sleep 1; }; }
udid=${IFIZBOX_15_UDID:-00008130-0018450C3661001C}
timeout 1500 pymobiledevice3 syslog live --udid "$udid" -pn OpenWhisprLocalKeyboard --label --out "$out/syslog.log" >/dev/null 2>"$out/syslog-err.log" &
syslog=$!
# The keyboard's log says which engine wrote a take: "Apple transcribed …", or "transcribed …" for Ribbon 1.
wrote() {
  local line; line=$({ grep -aE 'transcribed [0-9.]+ s in' "$out/syslog.log" || true; } | tail -1); say "$1: $line"
  case $1:$line in apple:*": Apple transcribed "*|ribbon:*": transcribed "*) ;; *) fail "the take was not written by $1" ;; esac
}
takes() {
  clean_note; mode Raw Polished
  wda key Dictate; wda seen Discard 5; sleep "${SPEECH_SECONDS:-30}"; wda key Done; sleep 10; shot "raw-$1"; wrote "$1"; say "Raw, $1: '$(note_text)'"
  clean_note; mode Polished Raw
  wda key Dictate; wda seen Discard 5; sleep "${SPEECH_SECONDS:-30}"; wda key Done; sleep 12; shot "polished-$1"; wrote "$1"; say "Polished, $1: '$(note_text)'"
}
wda launch "$app"; wda tap "name == 'setupLater'" 5 2>/dev/null || true
open_app; wda tap "name == 'openSettings'"; sleep 1; wda tap "label BEGINSWITH 'Models'"; sleep 1
ready="name == 'status ribbon-1' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')"
wda wait "$ready" 3 2>/dev/null || { wda tap "label == 'Download Ribbon 1'"; wda wait "$ready" 900; }
open_app; wda tap "label == 'Debug'"; wda tap "label == 'Start session'"
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 4 2>/dev/null || true
sleep 25  # Ribbon 1 loads for the first time
open_app -testKeyboardInput test-input.wav; sleep 1; wda stop "$app"; sleep 7
takes ribbon
open_app -testKeyboardSpeech apple; sleep 1; wda stop "$app"; sleep 7
takes apple
kill $syslog 2>/dev/null || true
wait $syslog 2>/dev/null || true
