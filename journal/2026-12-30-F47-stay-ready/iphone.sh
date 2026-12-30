# tools/device-test.sh --keep --no-build --then THIS: the app stays ready after a trip (F47).
# Build first: ios/build.sh --device. The first run downloads both models (1.8 GB) unless they are there.
# ONLY="takes hour expiry" runs those parts alone.
. "$root/journal/2026-12-28-F38-keyboard-records/helpers.sh"
part() { [ -z "${ONLY:-}" ] || case " $ONLY " in *" $1 "*) ;; *) false ;; esac; }
post() { pymobiledevice3 notification post --udid "${IFIZBOX_15_UDID:-00008130-0018450C3661001C}" "com.ryha.openwhisprlocal.test.$1" >/dev/null; }
note_text() { local t; t=$(wda text "type == 'XCUIElementTypeTextView'" 2>/dev/null) || t=''; [ "$t" = Note ] || printf '%s\n' "$t"; }
no_app() { ios15 kill "$app" >/dev/null 2>&1 || true; sleep 1; app_closed; }
clean_note() { wda stop com.apple.mobilenotes 2>/dev/null || true; sleep 1; wda launch com.apple.mobilenotes; sleep 2; wda tap "label == 'Done'" 2 2>/dev/null || true; wda tap "label == 'New note'" 5 2>/dev/null || wda tap "label == 'New Note'" 3 2>/dev/null || true; sleep 2; focus; use_keyboard; }
pid() { ios15 ps 2>/dev/null | python3 -Ic 'import json, sys
print(next((p["Pid"] for p in json.load(sys.stdin) if p["Name"] == "OpenWhisprLocal"), ""))' || true; }
count() { app_log; grep -c -- "$1" "$out/app-log.txt" || true; }
# take NAME: a 10 s take in a new note, then which app is in front until the note has text (40 s at most).
take() {
  local end now last=''
  clean_note; wda key Dictate; wda seen Discard 5; sleep 10; wda key Done
  end=$((SECONDS + 40)); : > "$out/$1-front.txt"
  while [ $SECONDS -lt $end ]; do
    now=$(front)
    if [ "$now" != "$last" ]; then echo "$(date +%T.%N | cut -c1-12) $now" >> "$out/$1-front.txt"; last=$now; fi
    if [ "$now" = com.apple.mobilenotes ] && [ -n "$(note_text)" ]; then break; fi
  done
  sleep 2
  say "$1, in front: $(tr '\n' ' ' < "$out/$1-front.txt")"
  say "$1, note: $(note_text | head -c 300)"
  shot "$1"
  [ -n "$(note_text)" ] || fail "$1: no text"
}
# unseen NAME: a take that the app, still the process $was, cleans up behind Notes.
unseen() {
  local before; before=$(count 'heard by the keyboard')
  take "$1"
  grep -q "$app" "$out/$1-front.txt" && fail "$1: the app was opened"
  [ "$(count 'heard by the keyboard')" = $((before + 1)) ] || fail "$1: the app did not clean it up"
  [ "$(pid)" = "$was" ] || fail "$1: another process of the app: $was, now $(pid)"
  grep 'heard by the keyboard' "$out/app-log.txt" | tail -1
}
trip() {  # the app is not running, so this one opens it
  wda stop "$app"; no_app; sleep 6; take "$1"
  was=$(pid); [ -n "$was" ] || fail "$1: the app does not run"
  say "$1: the app is process $was"
}
pick() {  # pick ROW CHOICE
  wda tap "label == '$1' AND type == 'XCUIElementTypeButton'"; sleep 1; shot "menu-${2// /-}"
  wda tap "type == 'XCUIElementTypeButton' AND label == '$2'"; sleep 1; shot "picked-${2// /-}"
}
settings() { open_app -testKeyboardInput ribbon-sample.wav; wda tap "name == 'openSettings'"; sleep 1; ui swipe 590 2000 590 900 0.3; sleep 1; }

wda stop "$app"
wda launch "$app" -testKeyboardInput ribbon-sample.wav; sleep 3
for step in 1 2 3 4; do
  if wda wait "name == 'setupTryField'" 3 2>/dev/null; then break; fi
  wda tap "name == 'setupNext'" 5 2>/dev/null || true
  wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 4 2>/dev/null || true
done
say "waiting for the models"
wda wait "name == 'setupTryField'" 1800; sleep 2
wda tap "name == 'setupLater'"; sleep 1; wda stop "$app"; sleep 7

# Without the microphone permission the first Dictate opens the app, which asks for it.
clean_note; wda key Dictate
wda tap "type == 'XCUIElementTypeButton' AND name == 'Open'" 3 2>/dev/null || true
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 8 2>/dev/null || true
sleep 4; wda key Done 2>/dev/null || true; sleep 3
wda stop "$app"; no_app; sleep 7

settings; pick 'With the app closed' 'Open the app'

if part takes; then
  trip 10-trip
  unseen 11-behind
  say "a real recording by the keyboard, 40 s"
  post keyboard-microphone; clean_note; had=$(count 'silence: interruption began')
  wda key Dictate; wda seen Discard 5; sleep 40; wda key Done; sleep 6; shot 12-microphone
  [ "$(count 'silence: interruption began')" -gt "$had" ] || fail "the real recording interrupted nothing"
  [ "$(pid)" = "$was" ] || fail "the app is gone after the real recording"
  post keyboard-sample; sleep 1
  unseen 13-after-microphone
fi

if part hour; then
  settings; pick 'Stay ready for' '8 hours'
  trip 20-trip
  ui home; ui lock-button; from=$(date +%s)
  say "locked at $(date +%T), for ${LOCKED:-3900} s"
  while [ $(($(date +%s) - from)) -lt "${LOCKED:-3900}" ]; do still_ours; sleep 60; done
  app_log; tail -3 "$out/app-log.txt"
  say "after $((($(date +%s) - from) / 60)) min locked the app is process $(pid)"
  ui wake; sleep 2
  unseen 21-after-the-hour
fi

if part expiry; then
  settings; pick 'Stay ready for' '15 minutes'
  trip 30-trip
  ui home; ui lock-button; from=$(date +%s)
  while [ $(($(date +%s) - from)) -lt 930 ]; do still_ours; sleep 30; done
  ui wake; sleep 2; app_log; tail -3 "$out/app-log.txt"
  grep -q 'no longer staying ready' "$out/app-log.txt" || fail "it did not end after 15 minutes"
  had=$(count 'return: ')
  take 31-expired
  [ "$(count 'return: ')" -gt "$had" ] || fail "the app was not opened after the time had passed"
  app_log; tail -8 "$out/app-log.txt"
fi
