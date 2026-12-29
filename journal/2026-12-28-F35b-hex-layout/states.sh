# A --then file for tools/device-test.sh: Hex's layout with our dictation, on the test iPhone, dark then light: an error (no
# speech model yet), rest, the trays, listening, processing, a Polished dictation with its Undo. Then Safari's address
# field before and after the iPhone goes from dark to light, the test field with the keyboard open meanwhile, a field that asks
# for a dark keyboard, a slide on the space bar, a hold on Dictate, and no Full Access. The names VoiceOver reads are in *.xml, and
# the keyboard's memory in dots.log. It downloads two models and puts the iPhone's look back.
#   tools/device-test.sh --keep --wav journal/2026-12-26-F15a-keyboard-on-iphone/filler.wav --then THIS
look=$(wda look '?')
say "the iPhone's look was $look"
address() { ui launch com.apple.mobilesafari; sleep 2; wda tap "name == 'TabBarItemTitle' OR label == 'Address' OR name == 'Address'" 10; sleep 1; }
field() { wda tap "name == 'tryField'"; use_keyboard; sleep 1; }
session() {
  open_app -testInput "$input" "$@"; sleep 1
  wda tap "label == 'Debug'"; wda tap "label == 'Start session'"
  wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 3 2>/dev/null || true
  sleep 3; wda tap "name == 'BackButton'"; sleep 1
}
at() { wda keyat "$1" >"$out/at.txt"; read -r x y <"$out/at.txt"; X=$(python3 -c "print(round($x * 3))") Y=$(python3 -c "print(round($y * 3))"); }
download() {  # NAME ID
  if ! wda wait "label == 'Download $1'" 4 2>/dev/null; then return; fi
  wda tap "label == 'Download $1'"
  wda wait "name == 'status $2' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" 1200
}
names() { ui source >"$out/$1.xml"; }
wda look dark
open_app; wda tap "name == 'openSettings'"; wda tap "label BEGINSWITH 'Models'"; sleep 1
if wda wait "label == 'Download Ribbon 1'" 4 2>/dev/null; then
  session; field; wda key Dictate; sleep 1; shot dark-error; names error
  open_app; wda tap "name == 'openSettings'"; wda tap "label BEGINSWITH 'Models'"; sleep 1
fi
download 'Ribbon 1' ribbon-1
download 'Text Edit 0.8B' openwhispr-text-edit-0.8b-v1-q8_0
pymobiledevice3 syslog live --udid "${IFIZBOX_15_UDID:-00008130-0018450C3661001C}" -pn OpenWhisprLocalKeyboard --label --out "$out/syslog.log" >/dev/null 2>"$out/syslog-err.log" &
syslog=$!
for now in dark light; do
  say "$now"
  wda look $now; sleep 1
  session; field; shot $now-rest; names $now-rest
  wda key 'Mode: Polished'; sleep 1; shot $now-mode; names $now-mode; wda key Raw; sleep 1; shot $now-raw
  wda key 'Mode: Raw'; sleep 1; wda key Polished; sleep 1
  wda key 'Language: Auto-detect'; sleep 1; shot $now-language; names $now-language
  wda key 'More languages…'; sleep 1; shot $now-more; wda key Close; sleep 1
  at Dictate
  ui tap $X $Y; sleep 2; shot $now-listening-1; shot $now-listening-2; names $now-listening; shot $now-listening-3
  at Done; ui tap $X $Y; for n in 1 2 3 4; do shot $now-processing-$n; done
  wda seen Undo 20; shot $now-inserted; names $now-inserted
  say "inserted: $(wda text "name == 'tryField'")"
  wda key Undo; sleep 1; shot $now-undone
  say "after Undo: $(wda text "name == 'tryField'")"
done
say "Safari, dark to light"
wda look dark; sleep 1
address; use_keyboard; sleep 1; shot safari-dark
wda look light; sleep 2; shot safari-open-meanwhile
ui home; sleep 1; address; wda seen Polished 4 || use_keyboard; sleep 1; shot safari-light
wda look dark; sleep 2; shot safari-dark-again
ui home
say "the test field, open meanwhile"
open_app; field; shot field-dark; wda look light; sleep 2; shot field-turned-light; wda look dark; sleep 2; shot field-turned-dark
wda look light; sleep 1
open_app -testDarkKeyboard; wda tap "name == 'darkField'"; use_keyboard; sleep 1; shot dark-in-light
wda look dark; sleep 1
say "Discard, and a hold on Dictate"
session; field
wda key Dictate; sleep 2; wda key Discard; sleep 1; shot discarded
at Dictate; python3 -I - "$x" "$y" <<'PY'
import json, sys, urllib.request
def call(path, body=None):
    r = urllib.request.Request("http://127.0.0.1:8100" + path, None if body is None else json.dumps(body).encode(), {"Content-Type": "application/json"})
    return json.load(urllib.request.urlopen(r, timeout=60))
s = "/session/" + call("/status")["sessionId"]
x, y = (round(float(v)) for v in sys.argv[1:3])
call(s + "/actions", {"actions": [{"type": "pointer", "id": "f", "parameters": {"pointerType": "touch"}, "actions": [
    {"type": "pointerMove", "duration": 0, "x": x, "y": y}, {"type": "pointerDown"}, {"type": "pause", "duration": 6000}, {"type": "pointerUp"}]}]})
PY
sleep 1; shot held; sleep 10; shot held-inserted
say "held: $(wda text "name == 'tryField'")"
kill $syslog 2>/dev/null || true
wait $syslog 2>/dev/null || true
grep -aE 'OpenWhisprLocal.*dots' "$out/syslog.log" | grep -av 'heard ' >"$out/dots.log" || true
cat "$out/dots.log"
say "without Full Access"
for try in 1 2 3 4 5; do
  wda stop com.apple.Preferences; ui open "App-prefs:$app"; sleep 2
  if wda tap "name == 'KEYBOARDS'" 5 2>/dev/null; then break; fi
done
wda off "type == 'XCUIElementTypeSwitch' AND label CONTAINS 'Full Access'"; sleep 1
wda stop com.apple.Preferences
open_app; wda tap "name == 'tryField'"; use_keyboard 'Open Settings'; sleep 1; shot full-access; names full-access
wda look "$look"
