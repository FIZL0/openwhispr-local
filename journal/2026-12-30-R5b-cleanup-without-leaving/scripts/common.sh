# R5b: shared by the --then files. $root is the spike copy.
J=/home/ryha/runs/openwhispr-local/s2/journal
. "$J/2026-12-28-F38-keyboard-records/helpers.sh"
pm() { pymobiledevice3 "$@" --udid 00008130-0018450C3661001C; }
spikelog() {
  ios15 file pull --app-group="$group" --remote=OpenWhisprLocal/spike.log --local="$out/spike.log" >/dev/null 2>&1 || true
}
tail_log() { spikelog; tail -n "${1:-20}" "$out/spike.log" 2>/dev/null || true; }
note_text() { local t; t=$(wda text "type == 'XCUIElementTypeTextView'" 2>/dev/null) || t=''; [ "$t" = Note ] || printf '%s\n' "$t"; }
no_app() { ios15 kill "$app" >/dev/null 2>&1 || true; sleep 1; }
clean_note() { wda stop com.apple.mobilenotes 2>/dev/null || true; sleep 1; wda launch com.apple.mobilenotes; sleep 2; wda tap "label == 'Done'" 2 2>/dev/null || true; wda tap "label == 'New note'" 5 2>/dev/null || wda tap "label == 'New Note'" 3 2>/dev/null || true; sleep 2; focus; use_keyboard; }
# The keyboard is up with its Dictate button, whatever a trip or a wait left.
ready() {
  if [ "$(front)" != com.apple.mobilenotes ] || ! wda seen Polished 3 2>/dev/null; then clean_note; fi
}
# The note's text is read after the keyboard is back, so that a text that waits for one has its chance.
take() { ready; wda key Dictate; wda seen Discard 5; sleep "$1"; wda key Done; }
# take_and_watch NAME SECS: a take of SECS, then which app is in front until the note has text (30 s at most).
take_watch() {
  local end now last='' done_at
  take "$2"
  done_at=$(date +%s.%N)
  end=$((SECONDS + 40))
  : > "$out/$1-front.txt"
  while [ $SECONDS -lt $end ]; do
    now=$(front)
    if [ "$now" != "$last" ]; then echo "$(date +%T.%N | cut -c1-12) $now" >> "$out/$1-front.txt"; last=$now; fi
    if [ "$now" = com.apple.mobilenotes ]; then
      if [ -n "$(note_text)" ]; then break; fi
    fi
  done
  sleep 3
  say "$1: in front: $(tr '\n' ' ' < "$out/$1-front.txt")"
  say "$1: note: $(note_text | head -c 300)"
  shot "$1"
}
allow_mic() {  # the app asks for the microphone on the first Dictate without it: allow it once, then close the app
  open_app -testKeyboardInput ribbon-sample.wav; sleep 2; wda stop "$app"; sleep 7
  clean_note
  wda key Dictate
  wda tap "type == 'XCUIElementTypeButton' AND name == 'Open'" 3 2>/dev/null || true
  wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 8 2>/dev/null || true
  sleep 4; wda key Done 2>/dev/null || true; sleep 3
  wda stop "$app"; no_app; sleep 7
}
stay() {  # stay WAY [more launch arguments]: the app opened with the spike's way, then left
  local way=$1; shift
  open_app -testKeyboardCleanup missing -testKeyboardInput ribbon-sample.wav -testInput "$input" -spikeStay "$way" "$@"
  sleep 3
}
