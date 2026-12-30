# tools/device-test.sh --no-build --wav test.wav --then THIS: what a fresh setup downloads, and a Polished take in Notes
# after it, as on an iPhone without Apple Intelligence (B16a).
# test.wav: said-short.txt of F46 (piper-tts, en_US-lessac-medium, 16 kHz). Build first: OWL_TEST_WAV=test.wav ios/build.sh --device
# Without --keep, so that no model of an earlier run is there: the setup downloads 1.4 GB (before the fix 1.8 GB).
# EXPECT=app: the code before the fix, where the app opens.
. "$root/journal/2026-12-28-F38-keyboard-records/helpers.sh"
udid=${IFIZBOX_15_UDID:-00008130-0018450C3661001C}
note_text() { local t; t=$(wda text "type == 'XCUIElementTypeTextView'" 2>/dev/null) || t=''; [ "$t" = Note ] || printf '%s\n' "$t"; }
speech() { { grep -a 'OpenWhisprLocal\]\[speech\]' "$out/syslog.log" || true; } | sed -E 's/^[0-9-]+ ([0-9:.]{12})[0-9]* .*\[([0-9]+)\] <[A-Z]+>: /\1 \2 /; s/ \[OpenWhisprLocal\]\[speech\]//' | grep -v 'memory peak' | tail -"${1:-12}"; }
# iOS starts an app's process by itself at times: it must not be there for the take.
no_app() { ios15 kill "$app" >/dev/null 2>&1 || true; sleep 1; app_closed; }
clean_note() { wda launch com.apple.mobilenotes; sleep 2; wda tap "label == 'Done'" 2 2>/dev/null || true; wda tap "label == 'New note'" 5 2>/dev/null || wda tap "label == 'New Note'" 3; sleep 2; focus; use_keyboard; }
# take NAME: a take in a new note, and which app is in front until the note has text (60 s at most).
take() {
  local end now last=''
  clean_note; no_app; wda key Dictate; wda seen Discard 5; sleep 9; wda key Done
  end=$((SECONDS + 60)); : > "$out/$1-front.txt"
  while [ $SECONDS -lt $end ]; do
    now=$(front)
    if [ "$now" != "$last" ]; then echo "$now" >> "$out/$1-front.txt"; last=$now; fi
    if [ "$now" = com.apple.mobilenotes ] && [ -n "$(note_text)" ]; then break; fi
  done
  sleep 1; shot "$1"; text=$(note_text)
  say "$1, in front: $(tr '\n' ' ' < "$out/$1-front.txt")"
  say "$1, text: $text"
  case $text in *[Uu]m,*|*[Uu]h,*|*Tuesday*) fail "$1: not cleaned up" ;; *Wednesday*'final report'*) ;; *) fail "$1: the text is not there" ;; esac
  if [ "${EXPECT:-notes}" = app ]; then grep -q "$app" "$out/$1-front.txt" || fail "$1: the app was not opened"
  else ! grep -q "$app" "$out/$1-front.txt" || fail "$1: the app was opened"; fi
}

pymobiledevice3 syslog live --udid "$udid" -pn OpenWhisprLocalKeyboard --label --out "$out/syslog.log" >/dev/null 2>"$out/syslog-err.log" &
syslog=$!
wda stop "$app"
wda launch "$app" -testKeyboardInput test-input.wav -testKeyboardCleanup missing; sleep 3
shot 10-welcome
for step in 1 2 3 4; do
  if wda wait "name == 'setupTryField'" 3 2>/dev/null; then break; fi
  wda tap "name == 'setupNext'" 5 2>/dev/null || true
  wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 4 2>/dev/null || true
done
say "the setup downloads the models"
wda wait "name == 'setupTryField'" 1800; sleep 2; shot 11-try-it
wda tap "name == 'setupLater'"; sleep 1
wda tap "name == 'openSettings'"; sleep 1; wda tap "label BEGINSWITH 'Models'"; sleep 1; shot 12-models
for size in 0.8b-v1-q8_0 2b-v1-q4_k_m; do say "Text Edit $size: $(wda text "name == 'status openwhispr-text-edit-$size'" 2>/dev/null || echo 'not there')"; done
got=0.8b-v1-q8_0 other=2b-v1-q4_k_m
if [ "${EXPECT:-notes}" = app ]; then got=2b-v1-q4_k_m other=0.8b-v1-q8_0; fi
here() { wda wait "name == 'status openwhispr-text-edit-$1' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" 3 2>/dev/null; }
here $got || fail "the setup did not download Text Edit $got"
! here $other || fail "the setup downloaded Text Edit $other"
wda stop "$app"; sleep 8
take 20-first
take 21-second
speech 40
kill $syslog 2>/dev/null || true
wait $syslog 2>/dev/null || true
