# tools/device-test.sh --then THIS: the dictate bar and the full keyboard lay out and type with the root view that lets
# keys click, and which of their keys ask iOS for a click (F36d). The device log has all of iOS, as the click is
# played outside the keyboard.
. "$root/journal/2026-12-28-F38-keyboard-records/helpers.sh"
. "$root/journal/2026-12-29-F36-full-keyboard/keys.sh"
udid=${IFIZBOX_15_UDID:-00008130-0018450C3661001C}
note_text() { wda text "type == 'XCUIElementTypeTextView'"; }
record() {  # record NAME: the device log from here to `recorded`, as NAME.log
  still_ours
  pymobiledevice3 syslog live --udid "$udid" --label --out "$out/$1.log" >/dev/null 2>"$out/$1-err.log" &
  syslog=$!; sleep 3
}
recorded() { sleep 2; kill $syslog 2>/dev/null || true; wait $syslog 2>/dev/null || true; }

say "the dictate bar"
wda launch "$app"; wda tap "name == 'setupLater'" 5 2>/dev/null || true
notes; wda tap "label == 'New note'" 3 2>/dev/null || true; sleep 2; focus; use_keyboard; shot 10-bar
record bar
for key in Comma Space Period; do wda key "$key"; sleep 1; done
recorded
note_text | grep -qF ", ." || fail "the bar's keys did not type"

say "the full keyboard"
open_app; wda tap "name == 'openSettings'"; sleep 1
wda on "type == 'XCUIElementTypeSwitch' AND name == 'usesFullKeyboard'"; sleep 1
wda stop $app; sleep 7; ios15 kill "$app.keyboard" >/dev/null 2>&1 || true
notes; wda tap "label == 'New note'" 3 2>/dev/null || true; sleep 2; focus; pick_keyboard 'OpenWhispr Local'
wda wait "name == 'fullKeyboardDictate'" 8 || fail "the full keyboard is not there"; sleep 3; shot 20-full
record full
type_keys ' hello there '
recorded
shot 21-full-typed; say "typed: $(note_text | tail -c 40)"
note_text | grep -qi 'hello there' || fail "the full keyboard's keys did not type"
