# A --then file for tools/device-test.sh: does the dictation keyboard still follow the app after things that may make iOS
# say that it goes away, while a transcription hangs (-testSpeechHangs)? Each round has to end with the error's words.
A=$out/app-log.txt
count() { app_log; grep -c -F -- "$1" "$A" || true; }
tap_if() { wda tap "type == 'XCUIElementTypeButton' AND name == '$1'" "${2:-2}" 2>/dev/null || true; }
notes() { ui launch com.apple.mobilenotes; sleep 2; }
main() { ui tap $BUTTON; }
finger() {  # finger X Y [X Y …]: one touch along these points, in points of the screen
  python3 -Ic '
import json, sys, urllib.request as u
base = "http://127.0.0.1:8100"
s = json.load(u.urlopen(base + "/status"))["sessionId"]
p = list(map(int, sys.argv[1:])); p = list(zip(p[::2], p[1::2]))
move = lambda q, ms: {"type": "pointerMove", "duration": ms, "x": q[0], "y": q[1]}
steps = [move(p[0], 0), {"type": "pointerDown"}] + [move(q, 500) for q in p[1:]] + [{"type": "pause", "duration": 200}, {"type": "pointerUp"}]
body = {"actions": [{"type": "pointer", "id": "f", "parameters": {"pointerType": "touch"}, "actions": steps}]}
u.urlopen(u.Request(f"{base}/session/{s}/actions", json.dumps(body).encode(), {"Content-Type": "application/json"}), timeout=60).read()' "$@"
}
disturb() {
  case $1 in
    drag) finger 200 400 200 760 200 400 ;;            # the keyboard half dragged away, and back
    control-center) finger 370 5 370 500; sleep 1; shot control-center-open; ui home; sleep 1 ;;
    lock) ui lock-button; sleep 2; ui wake; sleep 1 ;;
  esac
}
open_app; wda tap "name == 'openSettings'"; sleep 1; wda tap "label BEGINSWITH 'Models'"; sleep 1
if wda wait "label == 'Download Ribbon 1'" 4 2>/dev/null; then
  wda tap "label == 'Download Ribbon 1'"
  wda wait "name == 'status ribbon-1' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" 1200
fi
notes; wda tap "label == 'New note'"; sleep 2; use_keyboard; wda key Raw
for i in 1 2 3 4 5 6; do wda key Comma; done  # Notes needs text to be dragged
BUTTON=$(wda keyat Dictate | python3 -Ic 'print(*(round(float(n) * 3) for n in input().split()))')
for how in ${HOW:-none drag control-center lock}; do
  say "$how"
  open_app -testInput "$input" -testSpeechHangs; notes; wda seen Raw 3 2>/dev/null || use_keyboard Raw
  main; tap_if Open; sleep 7; n=$(count 'error transcriptionFailed'); main; sleep 1
  disturb "$how"; sleep 4; shot "$how-waiting"
  end=$((SECONDS + 60))
  until [ "$(count 'error transcriptionFailed')" -gt "$n" ]; do [ $SECONDS -lt $end ] || fail "no error in the log: $how"; sleep 0.3; done
  shot "$how-error"
done
wda text "type == 'XCUIElementTypeTextView'" || true
case $(wda text "type == 'XCUIElementTypeTextView'" 3 2>/dev/null) in ",,,"*) wda tap "label == 'More'"; sleep 1; wda tap "label == 'Delete'"; sleep 2 ;; esac
app_log; cat "$A"
