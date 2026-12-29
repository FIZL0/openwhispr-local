# tools/device-test.sh --then THIS: the full keyboard in Notes when the iPhone is turned (B11): the letters, the emoji
# panel and its search, each opened upright and then turned and back, and each opened turned and then put upright. The
# height of the keyboard must be the same whichever way it came there. The iPhone is upright again at the end.
. "$root/journal/2026-12-28-F38-keyboard-records/helpers.sh"
. "$root/journal/2026-12-29-F36-full-keyboard/keys.sh"
emoji_up="${EMOJI_KEY:-228 2268}"      # where the emoji key is drawn, in pixels
emoji_turned="${EMOJI_TURNED:-542 1063}"  # the same with the iPhone turned
other=UIA_DEVICE_ORIENTATION_LANDSCAPERIGHT  # LANDSCAPE is the left one
turn() {  # turn PORTRAIT|LANDSCAPE|$other
  still_ours
  python3 -Ic '
import json, sys, urllib.request
base = "http://127.0.0.1:8100"
sid = json.load(urllib.request.urlopen(base + "/status", timeout=30))["sessionId"]
req = urllib.request.Request(f"{base}/session/{sid}/orientation", json.dumps({"orientation": sys.argv[1]}).encode(),
                             {"Content-Type": "application/json"})
urllib.request.urlopen(req, timeout=60).read()' "$1"
  sleep 2
}
upright_again() { local c=$?; set +e; turn PORTRAIT || say "FAILED: could not turn the iPhone upright" >&2; return $c; }
trap 'upright_again; finish' EXIT
ours() { wda wait "name == 'fullKeyboardDictate'" 8 || fail "the full keyboard is not there"; }
# The boxes around a key, from WebDriverAgent's tree: the third from the end is the keyboard's own view.
height() { ui source >"$out/$1.xml"; python3 -Ic '
import sys, xml.etree.ElementTree as ET
root = ET.fromstring(sys.stdin.read())
up = {c: p for p in root.iter() for c in p}
names = {"Search emoji", "Close search", "fullKeyboardDictate", "Letters", "Dictate"}
for el in root.iter():
    if el.get("name") in names:
        boxes = []
        while el is not None:
            boxes.append((int(el.get("width")), int(el.get("height")))); el = up.get(el)
        print(*[f"{w}x{h}" for w, h in dict.fromkeys(boxes)]); break
else: print("?")' <"$out/$1.xml"; }
look() { shot "$1"; local h; h=$(height "$1"); say "$1: height $h"; echo "$1 $h" >>"$out/heights.txt"; }

wda launch "$app"; wda tap "name == 'setupLater'" 5 2>/dev/null || true
open_app; wda tap "name == 'openSettings'"; sleep 1
wda on "type == 'XCUIElementTypeSwitch' AND name == 'usesFullKeyboard'"; sleep 1
wda stop $app; sleep 7; ios15 kill "$app.keyboard" >/dev/null 2>&1 || true

open_part() {  # open_part letters|panel|search EMOJI_KEY, from the letters
  [ "$1" != letters ] || return 0
  ui tap $2 >/dev/null; sleep 1; wda seen 'Search emoji' 5 || fail "the emoji panel is not there"
  [ "$1" = panel ] || { wda key 'Search emoji'; sleep 1; }
}
close_part() {
  [ "$1" != search ] || { wda key 'Close search'; sleep 1; }
  [ "$1" = letters ] || { wda key Letters; sleep 1; }
}
say "opened upright, turned, and upright again"
notes; wda tap "label == 'New note'" 3 2>/dev/null || true; sleep 2; focus
pick_keyboard 'OpenWhispr Local'; ours; sleep 2
for part in letters panel search; do
  open_part $part "$emoji_up"; look "10-$part-upright"
  turn LANDSCAPE; look "11-$part-then-turned"
  turn PORTRAIT; look "12-$part-then-upright"
  turn $other; look "14-$part-then-turned-right"
  turn PORTRAIT; look "14-$part-upright-from-right"
  close_part $part
done
say "the panel at another category: the same emoji stay in view"
ui tap $emoji_up >/dev/null; sleep 1; wda key 'Food and drink' 2>/dev/null || ui tap 640 2268 >/dev/null; sleep 1
shot 13-food-upright; turn LANDSCAPE; shot 13-food-then-turned; turn PORTRAIT; shot 13-food-then-upright
ui swipe 900 2000 560 2000 1; sleep 2; shot 18-middle-0-upright
for i in 1 2 3; do turn LANDSCAPE; shot "18-middle-$i-turned"; turn PORTRAIT; shot "18-middle-$i-upright"; done
wda key Letters; sleep 1
say "More languages, over the keys"
ui swipe 1090 1647 800 1647; sleep 1; wda key 'Language: Auto-detect'; sleep 1; wda key 'More languages…'; sleep 1
shot 15-languages-upright; turn LANDSCAPE; shot 16-languages-then-turned; turn PORTRAIT; shot 17-languages-then-upright
wda key Close; sleep 1; wda key Close; sleep 1; ours
say "opened turned, then upright"
for part in letters panel search; do
  # Home and back in: the keyboard is put up afresh, on a turned iPhone.
  ui home >/dev/null; sleep 1; wda stop com.apple.mobilenotes; notes
  turn LANDSCAPE
  wda wait "name == 'Next keyboard'" 3 2>/dev/null || { ui tap 1200 400 >/dev/null; sleep 2; }
  ours; open_part $part "$emoji_turned"; look "20-$part-opened-turned"
  turn PORTRAIT; look "21-$part-then-upright"
  turn LANDSCAPE; look "22-$part-turned-again"
  turn PORTRAIT; close_part $part
done
cat "$out/heights.txt"
# As tall as when it is opened that way up: 253 and 204 pt, and the search's row above that.
python3 -Ic '
import sys
bad = 0
for line in sys.stdin:
    name, *boxes = line.split()
    turned = "turned" in name
    want = {"letters": (253, 204), "panel": (253, 204), "search": (297, 248)}[name.split("-")[1]][turned]
    is_ = int(boxes[-3].split("x")[1])
    if is_ != want: bad += 1; print(f"{name}: {is_} pt tall, not {want}")
sys.exit(bad > 0)' <"$out/heights.txt" || fail "the keyboard did not follow the iPhone"
