# tools/device-test.sh --then THIS: typing and dictating with the full keyboard off and on, in Notes and Safari, with the
# keyboard's memory for both (F36). With --keep it leaves the app and Ribbon 1 there for the next run.
. "$root/journal/2026-12-28-F38-keyboard-records/helpers.sh"
. "$root/journal/2026-12-29-F36-full-keyboard/keys.sh"
udid=${IFIZBOX_15_UDID:-00008130-0018450C3661001C}
note_text() { wda text "type == 'XCUIElementTypeTextView'"; }
count() { { note_text | grep -o 'Diff means' || true; } | wc -l; }
log_lines() { { grep -aE 'OpenWhisprLocal.*(speech|full-keyboard)' "$out/syslog.log" || true; } | grep -aoE '(<NOTICE>|<ERROR>).*' | tail -"${1:-3}"; }
address() { ui launch com.apple.mobilesafari; sleep 2; wda tap "name == 'TabBarItemTitle' OR label == 'Address' OR name == 'Address'" 10; sleep 1; }
address_text() { wda text "type == 'XCUIElementTypeTextField' AND (name == 'URL' OR label == 'Address' OR name == 'TabBarItemTitle')" 5; }
safari_has() { local t; t=$(address_text); say "Safari: $t"; case $t in *"$1"*) ;; *) fail "Safari's field has no '$1'" ;; esac; }
take() {  # take SECONDS: from Dictate to the text, in this keyboard
  wda key Dictate; wda seen Discard 5; sleep "$1"; shot "$2-recording"; wda key Done; sleep 4; shot "$2-text"; log_lines 2
}
full() {  # full on|off, in the app's Settings; the next keyboard starts afresh
  open_app; wda tap "name == 'openSettings'"; sleep 1
  wda "$1" "type == 'XCUIElementTypeSwitch' AND name == 'usesFullKeyboard'"; sleep 1; shot "setting-$1"
  wda stop $app; sleep 7; ios15 kill "$app.keyboard" >/dev/null 2>&1 || true
}
new() { notes; wda tap "label == 'New note'" 3 2>/dev/null || true; sleep 2; focus; }

say "Ribbon 1 and the microphone"
wda launch "$app"; wda tap "name == 'setupLater'" 5 2>/dev/null || true
open_app; wda tap "name == 'openSettings'"; sleep 1; wda tap "label BEGINSWITH 'Models'"; sleep 1
if wda wait "label == 'Download Ribbon 1'" 4 2>/dev/null; then
  wda tap "label == 'Download Ribbon 1'"
  wda wait "name == 'status ribbon-1' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" 900
fi
open_app; wda tap "label == 'Debug'"; wda tap "label == 'Start session'"
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 4 2>/dev/null || true
sleep 2; open_app -testKeyboardInput "$input"; sleep 1
pymobiledevice3 syslog live --udid "$udid" -pn OpenWhisprLocalKeyboard --label --out "$out/syslog.log" >/dev/null 2>"$out/syslog-err.log" &
syslog=$!

say "off by default: the dictate bar"
open_app; wda tap "name == 'openSettings'"; sleep 1; shot 10-setting-off
[ "$(wda text "type == 'XCUIElementTypeSwitch' AND name == 'usesFullKeyboard'")" = 0 ] || fail "the setting is on"
wda stop $app; sleep 7; ios15 kill "$app.keyboard" >/dev/null 2>&1 || true
new; use_keyboard; wda seen 'Mode: Raw' 2 2>/dev/null || { wda key 'Mode: Polished'; sleep 1; wda key Raw; sleep 1; }
for key in Comma Space Period; do wda key "$key"; done
note_text | grep -qF ", ." || fail "the bar's keys did not type"
sleep 12; before=$(count)
for i in 1 2 3; do take 8 "11-off-$i"; done
[ "$(count)" -ge $((before + 3)) ] || fail "not three texts with the setting off"
address; use_keyboard; take 5 12-off-safari; safari_has comparing
! grep -a 'full keyboard loaded' "$out/syslog.log" || fail "the framework was loaded with the setting off"

say "on: typing"
ours() { wda wait "name == 'fullKeyboardDictate'" 8 || fail "the full keyboard is not there"; }
full on; new; pick_keyboard 'OpenWhispr Local'; ours; sleep 12; shot 20-on; ours
type_keys ' teh quick brown fox jumpd over '; sleep 1; shot 21-typed; say "typed: $(note_text | tail -c 60)"
note_text | grep -q 'quick brown fox jumped over' || fail "autocorrect did not put the word right"
grep -a 'full keyboard loaded' "$out/syslog.log" || fail "the framework was not loaded"
type_keys 'keybo'; sleep 1; shot 22-suggestions
say "on: dictating"
before=$(count); for i in 1 2 3; do take 8 "23-on-$i"; done
[ "$(count)" -ge $((before + 3)) ] || fail "not three texts with the setting on"
type_keys 'and typing again '; sleep 1; shot 24-typed-after
say "the pickers"
ui swipe 1090 1647 800 1647 || true; sleep 1; shot 25-pickers
address; wda wait "name == 'fullKeyboardDictate'" 4 2>/dev/null || pick_keyboard 'OpenWhispr Local'; ours; sleep 2; type_keys 'hello '; shot 26-safari; safari_has ello; take 5 27-on-safari; safari_has comparing
log_lines 30 >"$out/memory.txt"; cat "$out/memory.txt"
say "off again"
full off; new; use_keyboard; shot 30-off-again
if [ -n "${MORE:-}" ]; then . "$MORE"; fi
kill $syslog 2>/dev/null || true
wait $syslog 2>/dev/null || true
