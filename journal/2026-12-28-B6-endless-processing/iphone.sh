# A --then file for tools/device-test.sh: dictations in a row in Notes, Polished, on any build. The first comes right
# after a fresh start of the app, once also while Ribbon 1's slow first load still runs.
#   tools/device-test.sh --then journal/2026-12-28-B6-endless-processing/iphone.sh
A=$out/app-log.txt
count() { app_log; grep -c -F -- "$1" "$A" || true; }
tap_if() { wda tap "type == 'XCUIElementTypeButton' AND name == '$1'" "${2:-2}" 2>/dev/null || true; }
notes() { ui launch com.apple.mobilenotes; sleep 2; }
main() { ui tap $BUTTON; }  # the large button, without looking for it: that takes 7 s
models() { wda tap "name == 'openSettings'"; sleep 1; wda tap "label BEGINSWITH 'Models'"; sleep 1; }
download() {  # NAME ID [WORDS]; nothing to do when it is there
  if ! wda wait "label == 'Download $1'" 4 2>/dev/null; then return; fi
  wda tap "label == 'Download $1'"
  wda wait "name == 'status $2' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use' ${3:-})" 1800
}
stop_and_wait() {  # NAME: Stop, then pictures until the text or an error is in the log
  local n end; n=$(count '| text '); end=$((SECONDS + 150))
  main; say "$1: Stop at $(date +%T)"; sleep 4; shot "$1-4-s-after-stop"
  until [ "$(count '| text ')" -gt "$n" ]; do
    if [ $SECONDS -ge $end ]; then shot "$1-still-waiting"; tail -15 "$A"; fail "no text after 150 s: $1"; fi
    sleep 1
  done
  sleep 1; shot "$1-done"; say "$1: $(grep -F '| text ' "$A" | tail -1)"
}

say "downloading the models"
open_app; models
download 'Ribbon 1' ribbon-1
download 'Text Edit 2B' openwhispr-text-edit-2b-v1-q4_k_m

say "a note, and where the large button is"
notes; wda tap "label == 'New note'"; sleep 2; use_keyboard; wda key Polished
BUTTON=$(wda keyat Dictate | python3 -Ic 'print(*(round(float(n) * 3) for n in input().split()))')
say "the large button is at $BUTTON"

say "right after a fresh start of the app, then in a row"
open_app -testInput "$input"; notes; main; tap_if Open; sleep 9; stop_and_wait first
for n in ${ROUNDS:-2 3 4 5}; do main; sleep 8; stop_and_wait "row-$n"; done

say "while Ribbon 1's first load runs"
open_app; models
wda tap "label == 'Delete Ribbon 1'" 30; wda tap "type == 'XCUIElementTypeButton' AND label == 'Delete'" 5; sleep 2
download 'Ribbon 1' ribbon-1 "OR label CONTAINS 'Getting ready'"
wda stop "$app"
notes; wda seen Polished 3 2>/dev/null || { wda tap "type == 'XCUIElementTypeTextView'"; use_keyboard; }
open_app -testInput "$input"; notes; main; tap_if Open 1; sleep 3; stop_and_wait first-load
main; sleep 8; stop_and_wait after-first-load

say "what is in the note"
wda text "type == 'XCUIElementTypeTextView'" | tee "$out/note.txt"
if [ -n "${EXTRA:-}" ]; then . "$EXTRA"; fi
for try in 1 2 3; do  # the notes of runs that stopped halfway too; never one with other words
  case $(wda text "type == 'XCUIElementTypeTextView'" 3 2>/dev/null) in "Diff means comparing"*) ;; *) break ;; esac
  wda tap "label == 'More'"; sleep 1; wda tap "label == 'Delete'"; sleep 3
done
app_log; cat "$A"
