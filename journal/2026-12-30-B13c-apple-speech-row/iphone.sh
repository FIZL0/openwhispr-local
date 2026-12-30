# A --then file: the row for Apple's speech files on the test iPhone (B13c). It takes the first of these languages whose
# files are not there, sees that they stay away without a tap, taps Download, and lets the keyboard use them.
#   OWL_TEST_WAV=french.wav ios/build.sh --device      (french.wav: said.txt, spoken; 16 kHz)
#   tools/device-test.sh --no-build --then THIS
# LANGUAGES, TAKE_LANGUAGE: which to try, and the one french.wav is in.
. "$root/journal/2026-12-28-F38-keyboard-records/helpers.sh"
udid=${IFIZBOX_15_UDID:-00008130-0018450C3661001C}
row="name == 'status apple-speech'"
note_text() { local t; t=$(wda text "type == 'XCUIElementTypeTextView'" || { sleep 3; wda text "type == 'XCUIElementTypeTextView'"; }); [ "$t" = Note ] || printf '%s\n' "$t"; }
clean_note() { wda launch com.apple.mobilenotes; sleep 2; wda tap "label == 'Done'" 2 2>/dev/null || true; wda tap "label == 'New note'" 5 2>/dev/null || wda tap "label == 'New Note'" 3; sleep 2; focus; }
models() { wda launch "$app"; wda tap "name == 'setupLater'" 3 2>/dev/null || true; wda tap "name == 'openSettings'"; sleep 1; wda tap "label BEGINSWITH 'Models'"; sleep 2; }
language() { wda launch "$app"; wda tap "name == 'setupLater'" 3 2>/dev/null || true; wda tap "name == 'openSettings'"; sleep 1; wda tap "label BEGINSWITH 'Language'"; sleep 1; wda tap "type == 'XCUIElementTypeSearchField'"; sleep 1; ui type "$1"; sleep 1; wda tap "type == 'XCUIElementTypeButton' AND label == '$1'"; sleep 1; }

say "Auto-detect"
models; shot 10-auto; wda wait "$row" 10; say "$(wda text "$row")"

say "a language Apple does not hear"
language Estonian; models; shot 11-estonian
if wda wait "$row" 3 2>/dev/null; then say "Estonian: $(wda text "$row")"; else say "Estonian: no row"; fi

picked=''
for l in ${LANGUAGES:-French Italian Spanish Portuguese German}; do
  language "$l"; models; now=$(wda text "$row"); say "$l: $now"
  case $now in *"not downloaded"*) picked=$l; break ;; esac
done
[ -n "$picked" ] || fail "every one of them is on the iPhone already"

say "$picked: nothing comes without a tap"
shot 12-not-there; sleep 90; say "after 90 s: $(wda text "$row")"
models; now=$(wda text "$row"); say "opened again: $now"
case $now in *"not downloaded"*) ;; *) fail "it came without a tap" ;; esac

say "the tap"
date '+%T tapped'; wda tap "label == \"Download Apple's speech files\""
shot 13-downloading
for _ in $(seq 60); do now=$(wda text "$row"); echo "$(date +%T) $now"; sleep 0.5; case $now in *"on this iPhone"*) break ;; esac; done
wda wait "$row AND label CONTAINS 'on this iPhone'" 300; date '+%T there'; shot 14-there
models; wda wait "$row AND label CONTAINS 'on this iPhone'" 5; say "opened again: $(wda text "$row")"

[ "$picked" = "${TAKE_LANGUAGE:-French}" ] || { say "no speech in $picked: no take"; return 0; }
say "the keyboard uses them, Ribbon 1 held back"
wda tap "label == 'Download Ribbon 1'"
wda wait "name == 'status ribbon-1' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" 900
open_app; wda tap "label == 'Debug'"; wda tap "label == 'Start session'"
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 4 2>/dev/null || true
sleep 2; open_app -testKeyboardInput test-input.wav; sleep 1; open_app -testKeyboardSpeech apple; sleep 1; wda stop "$app"; sleep 7
pymobiledevice3 syslog live --udid "$udid" -pn OpenWhisprLocalKeyboard --label --out "$out/syslog.log" >/dev/null 2>"$out/syslog-err.log" &
syslog=$!
clean_note; use_keyboard Mode
wda seen 'Mode: Raw' 2 2>/dev/null || { wda key 'Mode: Polished'; sleep 1; wda key Raw; sleep 1; }
wda key Dictate; wda seen Discard 5; sleep "${TAKE:-8}"; wda key Done; sleep 6; shot 20-take; say "text: '$(note_text)'"
kill $syslog 2>/dev/null || true; wait $syslog 2>/dev/null || true
grep -aE '\[OpenWhisprLocal\]\[speech\]' "$out/syslog.log" | tee "$out/speech.log" || say "the iPhone sent no log"
grep -q 'Apple transcribed' "$out/speech.log" || fail "the keyboard did not use Apple's files"
