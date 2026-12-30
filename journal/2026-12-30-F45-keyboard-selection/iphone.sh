# tools/device-test.sh --then THIS, with probe.patch applied: space runs the next attempt to select text (SelectionProbe),
# in Notes, Messages and a web page in Safari (F45). Nothing is sent; the note and the draft are deleted.
. "$root/journal/2026-12-28-F38-keyboard-records/helpers.sh"
udid=${IFIZBOX_15_UDID:-00008130-0018450C3661001C}
text=$'one two three\nfour five six\nseven eight nine'
names=(what-the-proxy-is selectedTextRange edit-actions arrow-characters marked marked-then-unmarked marked-unmarked-at-once
  marked-unmarked-part marked-inserted-over range-past-empty-mark move-from-marked delegate-calls extend-left
  extend-over-line-break then-tapped then-handle-dragged then-undone bold-word range-before-mark)
[ -z "${CAREFUL:-}" ] || names=(careful-left careful-over-line-break careful-back-and-forth careful-mixed-bold careful-then-undo)
wda_id() {
  local sid; sid=$(curl -s -m 20 http://127.0.0.1:8100/status | python3 -Ic 'import json, sys; print(json.load(sys.stdin)["sessionId"])')
  curl -s -m 60 -X "$1" -H 'Content-Type: application/json' ${3:+-d "$3"} "http://127.0.0.1:8100/session/$sid$2"
}
element() { wda_id POST /element "{\"using\": \"predicate string\", \"value\": \"$field\"}" | python3 -Ic 'import json, sys; print(json.load(sys.stdin)["value"]["ELEMENT"])'; }
write() {
  local e; e=$(element)
  wda_id POST "/element/$e/clear" '{}' >/dev/null
  wda_id POST "/element/$e/value" "$(python3 -Ic 'import json, sys; print(json.dumps({"value": [sys.argv[1]]}))' "$1")" >/dev/null
  sleep 0.6
}
corner() {  # the right end of the field's last line, in pixels
  python3 -Ic 'import json, sys; r = json.load(sys.stdin)["value"]; print(round((r["x"] + r["width"] - 14) * 3), round((r["y"] + r["height"] - 14) * 3))' < <(wda_id GET "/element/$(element)/rect")
}
bold() { wda_id POST /wda/doubleTap '{"x": 135, "y": 183}' >/dev/null; sleep 1.5; shot bold-selected; wda tap "label == 'Bold'" 4 || say "no Bold button"; sleep 1; }
attempts() {
  local n
  read -r sx sy < <(wda keyat Space); sx=${sx%.*} sy=${sy%.*}
  for n in "${names[@]}"; do
    write "$text"
    [ "$app_name" = notes ] && end_at='900 900' || end_at=$(corner)
    ui tap $end_at >/dev/null; sleep 1
    if [ $n = bold-word ] || [ $n = careful-mixed-bold ]; then [ "$app_name" != notes ] || { bold; ui tap $end_at >/dev/null; sleep 1; shot "$app_name-$n-before"; }; fi
    wda path "$sx,$sy" "$sx,$sy"
    if [ $n = careful-back-and-forth ]; then
      local k; for k in 1 2 3 4 5 6 7 8 9 10 11 12; do ios15 screenshot --output="$out/$app_name-moving-$k.png" >/dev/null 2>&1; done
      sleep 8
    fi
    sleep 2.6
    case $n in
      then-*) shot "$app_name-$n-before" ;;
    esac
    case $app_name in notes) word='135 183' ;; messages) word='192 578' ;; safari) word='204 339' ;; esac  # the middle of "nine", in points
    read -r wx wy <<<"$word"
    case $n in
      then-tapped) wda path "$wx,$wy" "$wx,$wy"; sleep 1.5 ;;
      then-handle-dragged) wda path "$((wx - 16)),$((wy - 16))" "$((wx - 60)),$((wy - 14))"; sleep 1.5 ;;
      careful-then-undo) shot "$app_name-$n-before"; if [ $app_name = notes ]; then ui tap 571 254; sleep 1.5; fi ;;
      then-undone) if [ $app_name = notes ]; then wda tap "label == 'Undo'" 3 || true; sleep 1.5; fi ;;
    esac
    shot "$app_name-$n"
    printf '%s %s: the field has %q\n' "$app_name" "$n" "$(wda text "$field")" | tee -a "$out/results.txt"
  done
  [ $app_name != notes ] || [ -z "${CAREFUL:-}" ] || apples
  write ''
}
apples() {  # Apple's keyboard on the same mixed text: one finger holds space, a second taps, the first goes left
  write "$text"; ui tap $end_at >/dev/null; sleep 1; bold; pick_keyboard English; sleep 1; ui tap $end_at >/dev/null; sleep 1
  wda_id POST /actions '{"actions": [
    {"type": "pointer", "id": "a", "parameters": {"pointerType": "touch"}, "actions": [
      {"type": "pointerMove", "duration": 0, "x": 196, "y": 759}, {"type": "pointerDown"}, {"type": "pointerMove", "duration": 900, "x": 196, "y": 759},
      {"type": "pointerMove", "duration": 700, "x": 195, "y": 759}, {"type": "pointerMove", "duration": 1500, "x": 135, "y": 759}, {"type": "pointerUp"}]},
    {"type": "pointer", "id": "b", "parameters": {"pointerType": "touch"}, "actions": [
      {"type": "pointerMove", "duration": 0, "x": 300, "y": 660}, {"type": "pointerMove", "duration": 1100, "x": 300, "y": 660}, {"type": "pointerDown"},
      {"type": "pointerMove", "duration": 100, "x": 300, "y": 660}, {"type": "pointerUp"}]}]}' > "$out/apple.json"
  sleep 1; shot apple-two-fingers
  printf 'apple: the field has %q\n' "$(wda text "$field")" | tee -a "$out/results.txt"
}
wda launch "$app"; wda tap "name == 'setupLater'" 5 2>/dev/null || true
pymobiledevice3 syslog live --udid "$udid" -pn OpenWhisprLocalKeyboard --label --out "$out/syslog.log" >/dev/null 2>"$out/syslog-err.log" &
syslog=$!
for app_name in ${APPS:-notes messages safari}; do
  say "$app_name"
  case $app_name in
    notes) field="type == 'XCUIElementTypeTextView'"; notes; wda tap "label == 'New note'" 3 2>/dev/null || true; sleep 2; focus ;;
    messages) field="name == 'messageBodyField'"; ui open "sms:+15555550100"; sleep 3; wda tap "$field" 10; sleep 1 ;;
    safari) field="type == 'XCUIElementTypeTextView'"; ui open "https://httpbin.org/forms/post"; sleep 6; wda tap "$field" 15; sleep 2 ;;
  esac
  use_keyboard; sleep 1
  attempts
  case $app_name in
    notes) wda tap "label == 'Done'" 2 2>/dev/null || true ;;
    messages) tap_if Cancel; tap_if 'Delete Draft' ;;
  esac
done
kill $syslog 2>/dev/null || true
wait $syslog 2>/dev/null || true
grep -aoE 'PROBE .*' "$out/syslog.log" > "$out/probe.txt" || true
