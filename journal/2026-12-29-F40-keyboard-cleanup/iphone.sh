# tools/device-test.sh --keep --no-build --then THIS: Polished cleaned in the dictation keyboard, with the app closed (F40).
# Build first with the speech of said.txt (piper-tts, en_US-lessac-medium, 16 kHz; its first line, 1.5 s quiet, the rest):
#   OWL_TEST_WAV=test.wav ios/build.sh --device
# It goes through the setup, which downloads both models (1.8 GB) unless they are there. ONLY="undo long" runs those parts after it.
. "$root/journal/2026-12-28-F38-keyboard-records/helpers.sh"
udid=${IFIZBOX_15_UDID:-00008130-0018450C3661001C}
# An empty note says "Note" itself. WebDriverAgent can still be with the app that was closed: asked once more then.
note_text() { local t; t=$(wda text "type == 'XCUIElementTypeTextView'" || { sleep 3; wda text "type == 'XCUIElementTypeTextView'"; }); [ "$t" = Note ] || printf '%s\n' "$t"; }
speech() { { grep -aE 'OpenWhisprLocal.*speech' "$out/syslog.log" || true; } | tail -"${1:-3}"; }
sessions() { app_log; grep -c 'session ready' "$out/app-log.txt" || true; }
titled() { wda wait "label == '$1' AND type == 'XCUIElementTypeStaticText'" "${2:-10}"; }
in_place() {
  [ "$(front)" = com.apple.mobilenotes ] || fail "Notes is not in front"
  [ "$(sessions)" = "$had" ] || fail "the app had a session"
}
# iOS starts an app's process by itself at times (F39 saw it too): it is ended, and must not be there for the take.
no_app() { ios15 kill "$app" >/dev/null 2>&1 || true; sleep 1; app_closed; }
# A note of its own each time: Notes opens the one it had.
clean_note() { wda launch com.apple.mobilenotes; sleep 2; wda tap "label == 'Done'" 2 2>/dev/null || true; wda tap "label == 'New note'" 5 2>/dev/null || wda tap "label == 'New Note'" 3; sleep 2; focus; use_keyboard "${1:-Polished}"; }
take() { wda key Dictate; wda seen Discard 5; sleep "$1"; wda key Done; }
prompt_page() { ui swipe 590 2000 590 700 0.3; sleep 1; wda tap "label BEGINSWITH 'Cleanup prompt'"; sleep 1; }
part() { [ -z "${ONLY:-}" ] || case " $ONLY " in *" $1 "*) ;; *) false ;; esac; }

pymobiledevice3 syslog live --udid "$udid" -pn OpenWhisprLocalKeyboard --label --out "$out/syslog.log" >/dev/null 2>"$out/syslog-err.log" &
syslog=$!
wda stop "$app"
wda launch "$app" -testKeyboardInput test-input.wav; sleep 3
for step in 1 2 3 4; do
  if wda wait "name == 'setupTryField'" 3 2>/dev/null; then break; fi
  wda tap "name == 'setupNext'" 5 2>/dev/null || true
  wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 4 2>/dev/null || true
done
say "waiting for the models"
wda wait "name == 'setupTryField'" 1800; sleep 2; had=$(sessions)

if part setup; then
  say "the setup's try-it step: cleaned in the keyboard"
  use_keyboard; take 7; sleep 0.4; shot 10-setup-cleaning
  titled "You\\'re all set" 30; sleep 1; shot 11-setup-landed
  say "in the field: $(wda text "name == 'setupTryField'")"; speech
  wda tap "name == 'setupNext'"
else wda tap "name == 'setupLater'"; fi
sleep 1; wda stop "$app"; sleep 8

if part short; then
  say "Polished with the app closed"
  clean_note; no_app; take 7; sleep 0.6; shot 20-cleaning; sleep 5; shot 21-cleaned; in_place
  text=$(note_text); say "text: $text"; speech
  case $text in *[Uu]m,*|*[Uu]h,*|*'the, the'*|*Tuesday*) fail "not cleaned up" ;; *Wednesday*'final report'*) ;; *) fail "the text is not there" ;; esac
  [ -z "$(files)" ] || fail "the recording is still there"
fi

if part undo; then
  say "Undo gives the words as heard"
  clean_note; take 7; sleep 1.5; shot 22-again; wda key Undo; sleep 1; speech; in_place; say "undone: $(note_text)"; shot 23-undone
fi

if part long; then
  say "3.4 minutes, 770 words"
  clean_note; take 206; sleep 3; shot 40-long-cleaning
  for i in $(seq 40); do sleep 2; if [ -n "$(note_text)" ]; then break; fi; done
  sleep 1; shot 41-long; in_place; note_text > "$out/long.txt"; wc -w "$out/long.txt"; speech 6
fi

if part cancel; then
  say "Cancel while it is cleaned up"  # a take of 1.7 min, so that there is time for it
  clean_note; take 100; sleep 1.5; shot 30-cleaning; ui tap 96 2097; sleep 0.5; shot 31-cancelled; sleep 15
  text=$(note_text); say "after Cancel: '$text'"; speech 4
  [ -z "$text" ] || fail "inserted after Cancel"
  [ "$(files | grep -c .)" -ge 1 ] || fail "the recording is not kept"
fi

if part language; then
  say "a language Apple's model does not know"
  open_app; wda tap "name == 'openSettings'"; sleep 1; wda tap "label BEGINSWITH 'Language'"; sleep 1
  wda tap "label == 'Bulgarian'"; sleep 1; wda stop "$app"; sleep 8
  clean_note; take 7; sleep 1.5; shot 50-language; in_place; say "text: $(note_text)"; speech
  open_app; wda tap "name == 'openSettings'"; sleep 1; wda tap "label BEGINSWITH 'Language'"; sleep 1
  wda tap "label == 'Auto-detect'"; sleep 1; wda stop "$app"; sleep 8
fi

if part failure; then
  say "a prompt too long for the model: the raw text, and the setup does not end"
  open_app; wda tap "name == 'openSettings'"; sleep 1; prompt_page
  wda tap "name == 'promptEditor'"; sleep 1
  wda set "name == 'promptEditor'" "$(python3 -Ic 'print("漢字" * 2250, end="")')"; sleep 2
  wda stop "$app"; sleep 8
  clean_note; take 7; sleep 3; shot 60-failed; in_place; say "text: $(note_text)"; speech
  open_app; wda tap "name == 'openSettings'"; sleep 1; wda tap "name == 'openSetup'"; wda wait "name == 'setupTryField'" 10; sleep 1
  use_keyboard; take 7; wda wait "name == 'setupUnpolished'" 20; shot 61-setup-unpolished
  open_app; wda tap "name == 'openSettings'"; sleep 1; prompt_page
  wda tap "label == 'Reset to default'"; sleep 1; ui tap 537 1606; sleep 1  # by place, as in F37b
fi
kill $syslog 2>/dev/null || true
wait $syslog 2>/dev/null || true
grep -aE 'OpenWhisprLocal.*speech' "$out/syslog.log" > "$out/speech.log"; cat "$out/speech.log"
