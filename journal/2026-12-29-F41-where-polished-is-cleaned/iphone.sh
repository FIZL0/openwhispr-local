# tools/device-test.sh --keep --no-build --then THIS: where Polished text is cleaned up with the app closed (F41).
# Build first with the first line of F40's said.txt, spoken by piper-tts (en_US-lessac-medium), then 30 s of quiet, 16 kHz:
#   OWL_TEST_WAV=test.wav ios/build.sh --device
# The first run downloads both models (1.8 GB) unless they are there. ONLY="app missing" runs those parts alone.
. "$root/journal/2026-12-28-F38-keyboard-records/helpers.sh"
note_text() { local t; t=$(wda text "type == 'XCUIElementTypeTextView'" || { sleep 3; wda text "type == 'XCUIElementTypeTextView'"; }); [ "$t" = Note ] || printf '%s\n' "$t"; }
handovers() { app_log; grep -c 'heard by the keyboard' "$out/app-log.txt" || true; }
sessions() { app_log; grep -c 'session ready' "$out/app-log.txt" || true; }
# iOS starts an app's process by itself at times: it is ended, and must not be there for the take.
no_app() { ios15 kill "$app" >/dev/null 2>&1 || true; sleep 1; app_closed; }
clean_note() { wda launch com.apple.mobilenotes; sleep 2; wda tap "label == 'Done'" 2 2>/dev/null || true; wda tap "label == 'New note'" 5 2>/dev/null || wda tap "label == 'New Note'" 3; sleep 2; focus; use_keyboard; }
take() { wda key Dictate; wda seen Discard 5; sleep "$1"; wda key Done; }
part() { [ -z "${ONLY:-}" ] || case " $ONLY " in *" $1 "*) ;; *) false ;; esac; }
# Which app is in front, a few times a second, into $out/NAME-front.txt, until the note has text again.
watch_front() {
  local end=$((SECONDS + ${2:-30})) now last=''
  : > "$out/$1-front.txt"
  while [ $SECONDS -lt $end ]; do
    now=$(front)
    if [ "$now" != "$last" ]; then echo "$(date +%T.%N | cut -c1-12) $now" >> "$out/$1-front.txt"; last=$now; fi
    if [ "$now" = com.apple.mobilenotes ] && [ -n "$(note_text 2>/dev/null)" ]; then break; fi
  done
  say "$1, in front: $(tr '\n' ' ' < "$out/$1-front.txt")"
}
cleaned() {
  local text; text=$(note_text); say "$1: $text"
  case $text in *[Uu]m,*|*[Uu]h,*|*'the, the'*|*Tuesday*) fail "$1: not cleaned up" ;; *Wednesday*'final report'*) ;; *) fail "$1: the text is not there" ;; esac
  [ "$(printf '%s' "$text" | grep -o 'final report' | wc -l)" = 1 ] || fail "$1: inserted twice"
  [ -z "$(files)" ] || fail "$1: the recording is still there"
}
settings() { open_app "$@"; wda tap "name == 'openSettings'"; sleep 1; }
pick() {  # pick CHOICE
  settings; ui swipe 590 2000 590 900 0.3; sleep 1
  wda tap "label == 'With the app closed' AND type == 'XCUIElementTypeButton'"; sleep 1; shot "menu-${1%% *}"
  wda tap "type == 'XCUIElementTypeButton' AND label == '$1'"; sleep 1; shot "picked-${1%% *}"
  wda stop "$app"; sleep 7
}

wda stop "$app"
wda launch "$app" -testKeyboardInput test-input.wav; sleep 3
for step in 1 2 3 4; do
  if wda wait "name == 'setupTryField'" 3 2>/dev/null; then break; fi
  wda tap "name == 'setupNext'" 5 2>/dev/null || true
  wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 4 2>/dev/null || true
done
say "waiting for the models"
wda wait "name == 'setupTryField'" 1800; sleep 2
wda tap "name == 'setupLater'"; sleep 1; wda stop "$app"; sleep 8

if part keyboard; then
  say "nothing picked: cleaned in the keyboard, the app stays closed"
  clean_note; no_app; before=$(handovers); take 10; watch_front keyboard; shot 10-keyboard
  cleaned "in the keyboard"
  grep -q "$app" "$out/keyboard-front.txt" && fail "the app was opened"
  [ "$(handovers)" = "$before" ] || fail "the app cleaned it up"
fi

if part missing; then
  say "nothing picked, as without Apple Intelligence: the app is opened"
  open_app -testKeyboardCleanup missing; sleep 1; wda stop "$app"; sleep 7
  clean_note; no_app; before=$(handovers); take 10; watch_front missing 40; cleaned "without Apple Intelligence"
  [ "$(handovers)" = $((before + 1)) ] || fail "the app did not clean it up"
  open_app -testKeyboardCleanup works; sleep 1; wda stop "$app"; sleep 7
fi

if part app; then
  pick 'Open the app'
  for run in 1 2; do
    say "Open the app, run $run"
    clean_note; no_app; before=$(handovers); had=$(sessions); take 10; sleep 1.2; shot "20-app-$run"; watch_front "app$run"; sleep 1; shot "21-app-$run"
    cleaned "by the app"
    grep -q "$app" "$out/app$run-front.txt" || say "the app was not seen in front (the picture says)"
    [ "$(handovers)" = $((before + 1)) ] || fail "the app did not clean it up"
    [ "$(sessions)" = "$had" ] || fail "the app turned the microphone on"
    grep 'heard by the keyboard\|return:' "$out/app-log.txt" | tail -2
    sleep 8
  done
fi

if part back; then
  pick 'In the keyboard'
  say "picked again: in the keyboard"
  clean_note; no_app; before=$(handovers); take 10; watch_front back; cleaned "in the keyboard again"
  [ "$(handovers)" = "$before" ] || fail "the app cleaned it up"
fi
