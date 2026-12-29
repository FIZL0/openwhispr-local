# tools/device-test.sh --then THIS: swiping, tapping and dictating with the full keyboard in Notes, with the keyboard's
# memory before and after the swipes (F36b).
. "$root/journal/2026-12-28-F38-keyboard-records/helpers.sh"
. "$root/journal/2026-12-29-F36-full-keyboard/keys.sh"
udid=${IFIZBOX_15_UDID:-00008130-0018450C3661001C}
note_text() { wda text "type == 'XCUIElementTypeTextView'"; }
count() { { note_text | grep -o 'Diff means' || true; } | wc -l; }
log_lines() { { grep -aE 'OpenWhisprLocal.*(speech|full-keyboard)' "$out/syslog.log" || true; } | grep -aoE '(<NOTICE>|<ERROR>).*' | tail -"${1:-3}"; }
ours() { wda wait "name == 'fullKeyboardDictate'" 8 || fail "the full keyboard is not there"; }
take() {  # take SECONDS NAME: a dictation in this keyboard, and what the log says of its memory
  local n; n=$(count)
  wda key Dictate; wda seen Discard 5; sleep "$1"; wda key Done; sleep 5; shot "$2"; log_lines 2
  [ "$(count)" -gt "$n" ] || fail "no dictated text ($2)"
}
swipe_word() {  # swipe_word WORD: one finger over its letters
  local i x y points=()
  for ((i = 0; i < ${#1}; i++)); do
    read -r x y < <(key_at "${1:i:1}")
    [ "$i" = 0 ] || [ "${1:i:1}" != "${1:i-1:1}" ] || continue
    points+=("$((x / 3)),$((y / 3))")
  done
  wda path "${points[@]}"; sleep 1
}

say "Ribbon 1, the microphone and the setting"
wda launch "$app"; wda tap "name == 'setupLater'" 5 2>/dev/null || true
open_app; wda tap "name == 'openSettings'"; sleep 1; wda tap "label BEGINSWITH 'Models'"; sleep 1
if wda wait "label == 'Download Ribbon 1'" 4 2>/dev/null; then
  wda tap "label == 'Download Ribbon 1'"
  wda wait "name == 'status ribbon-1' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" 900
fi
open_app; wda tap "label == 'Debug'"; wda tap "label == 'Start session'"
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 4 2>/dev/null || true
sleep 2; open_app -testKeyboardInput "$input"; sleep 1
wda tap "name == 'openSettings'"; sleep 1
wda on "type == 'XCUIElementTypeSwitch' AND name == 'usesFullKeyboard'"; sleep 1
wda stop $app; sleep 7; ios15 kill "$app.keyboard" >/dev/null 2>&1 || true
pymobiledevice3 syslog live --udid "$udid" -pn OpenWhisprLocalKeyboard --label --out "$out/syslog.log" >/dev/null 2>"$out/syslog-err.log" &
syslog=$!

notes; wda tap "label == 'New note'" 3 2>/dev/null || true; sleep 2; focus
pick_keyboard 'OpenWhispr Local'; ours; sleep 12
say "before: the mode is Raw, and two takes"
ui swipe 1090 1647 800 1647 || true; sleep 1; shot 10-pickers
wda seen 'Mode: Raw' 2 2>/dev/null || { wda key 'Mode: Polished'; sleep 1; wda key Raw; sleep 1; }
type_keys ' '; sleep 1; ours  # typing puts the suggestions and Dictate back
take 8 11-take-before; take 8 12-take-before
type_keys ' '; sleep 1
say "three swiped words"
for word in hello keyboard world; do
  swipe_word $word; shot "20-$word"
  say "after $word: $(note_text | tail -c 40)"
  note_text | tail -c 60 | grep -qi "$word" || fail "the swipe did not type $word"
done
note_text | grep -qi 'hello keyboard world' || fail "the three words are not one after the other"
say "tapping after it"
type_keys ' teh quick '; sleep 1; note_text | grep -q 'the quick' || fail "tapping did not type, or was not put right"
say "after: two takes"
take 8 30-take-after; take 8 31-take-after
log_lines 40 >"$out/memory.txt"; cat "$out/memory.txt"
kill $syslog 2>/dev/null || true
wait $syslog 2>/dev/null || true
