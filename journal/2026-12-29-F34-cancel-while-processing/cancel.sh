# A --then file for tools/device-test.sh: Cancel while the keyboard is processing, on the test iPhone. First with a
# transcription that never returns (-testSpeechHangs), then in a real Polished dictation, each followed by a dictation
# that has to be inserted. Then what Recent has. It downloads two models.
#   tools/device-test.sh --wav journal/2026-12-26-F15a-keyboard-on-iphone/filler.wav --then THIS
session() {
  open_app -testInput "$input" "$@"; sleep 1
  wda tap "label == 'Debug'"; wda tap "label == 'Start session'"
  wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 3 2>/dev/null || true
  sleep 3; wda tap "name == 'BackButton'"; sleep 1
  wda tap "name == 'tryField'"; use_keyboard; sleep 1
}
at() { wda keyat "$1" | python3 -Ic 'print(*(round(float(n) * 3) for n in input().split()))'; }
download() {  # NAME ID
  if ! wda wait "label == 'Download $1'" 4 2>/dev/null; then return; fi
  wda tap "label == 'Download $1'"
  wda wait "name == 'status $2' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" 1200
}
field() { wda text "name == 'tryField'"; }
recent() {  # NAME: a picture of Recent
  open_app; wda tap "name == 'openRecent'"; sleep 1; shot "$1"; ui source >"$out/$1.xml"
}
open_app; wda tap "name == 'openSettings'"; wda tap "label BEGINSWITH 'Models'"; sleep 1
download 'Ribbon 1' ribbon-1
download 'Text Edit 0.8B' openwhispr-text-edit-0.8b-v1-q8_0

say "a transcription that never returns"
session -testSpeechHangs
before=$(field)
START=$(at Dictate)
ui tap $START; sleep 6
X=$(at Discard); DONE=$(at Done); say "the X is at $X, Done at $DONE"
shot hang-listening
ui tap $DONE; sleep 1; shot hang-processing; ui source >"$out/hang-processing.xml"
wda seen Cancel 5 || fail "no Cancel while processing"
say "Cancel is at $(at Cancel)"
sleep 3; shot hang-processing-slow
ui tap $X; shot hang-cancelled
wda seen Dictate 5 || fail "not at rest after Cancel"
[ "$(field)" = "$before" ] || fail "something was inserted: $(field)"
say "the next dictation, straight away"
ui tap $START; sleep 6; ui tap $DONE
for n in $(seq 40); do [ "$(field)" = "$before" ] || break; sleep 1; done
shot hang-next; after=$(field); say "inserted: $after"
[ "$after" != "$before" ] || fail "the next dictation gave no text"

say "a real one, cancelled at once after Done"
session
before=$(field)
ui tap $START; sleep 40; ui tap $DONE; ui tap $X; shot real-cancelled
wda seen Dictate 5 || fail "not at rest after Cancel"
sleep 8; shot real-later
[ "$(field)" = "$before" ] || fail "something was inserted: $(field)"
ui tap $START; sleep 6; ui tap $DONE
for n in $(seq 40); do [ "$(field)" = "$before" ] || break; sleep 1; done
after=$(field); say "inserted: $after"; shot real-next
[ "$after" != "$before" ] || fail "the next dictation gave no text"
recent recent
wda wait "name == 'copyRecent' OR name == 'retryRecording'" 5 || fail "Recent has nothing of the cancelled dictations"
