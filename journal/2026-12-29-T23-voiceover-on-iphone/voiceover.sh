# A --then file for tools/device-test.sh: VoiceOver really on, on the test iPhone, moved with its own gestures (a flick, a
# double tap). VoiceOver's Caption Panel writes what it speaks at the bottom of the screen, and `heard` reads that from
# screenshots. It turns VoiceOver and the Caption Panel off again, also after a failure. It needs tesseract and ImageMagick.
#   tools/device-test.sh --keep --wav journal/2026-12-26-F15a-keyboard-on-iphone/filler.wav --then THIS
# PARTS="screens keyboard undo full" picks parts. PARTS=cancel needs a minute of speech:
#   ffmpeg -stream_loop 7 -i journal/2026-12-26-F15a-keyboard-on-iphone/filler.wav -c copy long.wav
# The models must be on the iPhone (an earlier --keep run).
eval "$(sed -n '/^address()/,/^names()/p' "$root/journal/2026-12-28-F35b-hex-layout/states.sh")"
captions() {  # captions on|off
  wda stop com.apple.Preferences; wda launch com.apple.Preferences; sleep 1
  wda tap "label == 'Accessibility'" 5 2>/dev/null || { ui swipe 600 1900 600 900 0.3; sleep 1; wda tap "label == 'Accessibility'"; }
  sleep 1; wda tap "label BEGINSWITH 'VoiceOver'"; sleep 1
  ui swipe 600 2100 600 700 0.3; sleep 1; ui swipe 600 1900 600 1300 0.3; sleep 1
  wda "$1" "name == 'CaptionPanel'"; sleep 1; shot "captions-$1"; wda stop com.apple.Preferences
}
speak() { ios15 voiceover enable; sleep 4; }
quiet() { ios15 voiceover disable; sleep 1; }
next() { ui swipe 400 1200 900 1200 0.08; }
twice() {  # a double tap, anywhere: activates what VoiceOver's cursor is on. More than this in one call gets garbled.
  python3 -I - <<'PY'
import json, urllib.request
def call(path, body=None):
    r = urllib.request.Request("http://127.0.0.1:8100" + path, None if body is None else json.dumps(body).encode(), {"Content-Type": "application/json"})
    return json.load(urllib.request.urlopen(r, timeout=60))
down, up, wait = {"type": "pointerDown"}, {"type": "pointerUp"}, lambda ms: {"type": "pause", "duration": ms}
call("/session/" + call("/status")["sessionId"] + "/actions", {"actions": [{"type": "pointer", "id": "f",
    "parameters": {"pointerType": "touch"}, "actions": [{"type": "pointerMove", "duration": 0, "x": 196, "y": 420},
    down, wait(40), up, wait(90), down, wait(40), up]}]})
PY
}
heard() {  # heard NAME SECS: each phrase the Caption Panel shows in that time, with the seconds since the start
  local id=$1-$(date +%H%M%S) from now t last='' f
  from=$(date +%s%3N); now=$from
  while [ $((now - from)) -lt $(($2 * 1000)) ]; do
    ios15 screenshot --output="$out/$id-$(printf %05d $((now - from))).png" >/dev/null 2>&1; now=$(date +%s%3N)
  done
  for f in "$out/$id"-*.png; do
    t=$(magick "$f" -crop 1179x80+0+2452 +repage -colorspace Gray -negate -resize 200% png:- | tesseract - - --psm 6 2>/dev/null | tr '\n' ' ')
    [ "$t" = "$last" ] || say "$1 $(basename "$f" .png | grep -o '.....$') ms: $t"; last=$t
  done
}
during() { local n=$1 s=$2; shift 2; heard "$n" "$s" & local p=$!; sleep 1; "$@"; wait $p; }  # what it says while COMMAND runs
walk() {  # walk NAME N: what it says at each flick to the right, at most N, until the same comes twice
  local n now was=''
  for n in $(seq "$2"); do
    next; sleep 0.8; now=$(heard "$1$n" 1 | sed 's/.* ms: //' | tail -1); say "$1 $n: $now"
    [ "$now" != "$was" ] || break; was=$now
  done
}
screen() {  # screen NAME N QUERY ARGS…: open the app with ARGS, tap QUERY, walk through what is there
  local name=$1 n=$2 q=$3; shift 3
  quiet; wda launch "$app" "$@"; sleep 2; [ -z "$q" ] || { wda tap "$q"; sleep 1; }
  speak; heard "$name" 1; walk "$name" "$n"
}
full() { open_app; wda tap "name == 'openSettings'"; sleep 1; wda "$1" "type == 'XCUIElementTypeSwitch' AND name == 'usesFullKeyboard'"; sleep 1
  wda stop "$app"; sleep 7; ios15 kill "$app.keyboard" >/dev/null 2>&1 || true; }
listen() { ui tap 1080 2095; sleep 2; twice; sleep 8; }  # touch Dictate, double tap, speak

parts=${PARTS:-screens keyboard undo full}
trap 'code=$?; set +e; quiet; captions off; (exit $code); finish' EXIT
captions on
case $parts in *screens*)
  screen home 14 '' -testHome ready
  screen settings 40 "name == 'openSettings'" -testHome ready
  screen recent 14 "name == 'openRecent'" -testHome ready -testRecent dictations
  screen meetings 14 "name == 'openMeetings'" -testHome ready -testMeetings list
  for s in welcome keyboard keyboard-on; do screen setup-$s 10 '' -testSetup $s; done
  for s in starting swipe-back swipe-back-host failed; do screen trip-$s 7 '' -testHome ready -testTrip $s; done ;;
esac
case $parts in *keyboard*)
  quiet; session; field; speak
  ui tap 60 1965; heard mark 2; walk keyboard 16
  ui tap 1080 2095; sleep 2; during start 8 twice; during done 16 twice ;;
esac
then_touch() { twice; sleep "$2"; ui tap $1 2>/dev/null; sleep 0.3; twice; }  # finish the dictation, touch X Y, activate that
case $parts in *undo*)
  quiet; session; field; speak; listen; during undo 16 then_touch '385 1968' 1
  quiet; shot undo-after; say "after Undo: $(wda text "name == 'tryField'" 3 || true)" ;;
esac
case $parts in *cancel*)  # with --wav of a minute, so that Processing lasts long enough to reach the X
  quiet; session; field; speak; listen; sleep "${SPEAK:-55}"; during cancel 14 then_touch '105 2095' 0
  quiet; shot cancel-after; say "after Cancel: $(wda text "name == 'tryField'" 3 || true)" ;;
esac
case $parts in *full*)
  quiet; full on; open_app; wda tap "name == 'tryField'"; sleep 2; speak; walk full 16
  for p in '126 1950' '560 2109' '1090 1950'; do ui tap $p; heard "letter at $p" 2; done
  quiet; full off ;;
esac
