# tools/device-test.sh --then THIS: the emoji panel before and after its search, dark and light, and that the emoji the
# person uses stay in place on the screen (F36a1).
. "$root/journal/2026-12-28-F38-keyboard-records/helpers.sh"
. "$root/journal/2026-12-29-F36-full-keyboard/keys.sh"
emoji_key="${EMOJI_KEY:-228 2268}"
grid_emoji() { wda keyat 'melting face'; }  # one that only the grid has
look=$(wda look '?')
wda launch "$app"; wda tap "name == 'setupLater'" 5 2>/dev/null || true
open_app; wda tap "name == 'openSettings'"; sleep 1
wda on "type == 'XCUIElementTypeSwitch' AND name == 'usesFullKeyboard'"; sleep 1
wda stop $app; sleep 7; ios15 kill "$app.keyboard" >/dev/null 2>&1 || true
round() {  # round NAME: the panel, its search and back, twice
  notes; wda tap "label == 'New note'" 3 2>/dev/null || true; sleep 2; focus
  wda wait "name == 'fullKeyboardDictate'" 5 2>/dev/null || pick_keyboard 'OpenWhispr Local'
  wda wait "name == 'fullKeyboardDictate'" 8 || fail "the full keyboard is not there"; sleep 1
  ui tap $emoji_key >/dev/null; sleep 1; shot "$1-1-panel"; local before after; before=$(grid_emoji)
  for i in 1 2; do
    wda key 'Search emoji'; sleep 1; type_keys 'dog'; sleep 1; shot "$1-2-search"
    wda key 'Close search'; sleep 1; shot "$1-3-again-$i"; after=$(grid_emoji)
    say "$1: an emoji of the grid at $before, then at $after"
    [ "$before" = "$after" ] || { wda look "$look"; fail "the emoji moved"; }
  done
  wda key Letters; sleep 1; shot "$1-4-letters"
}
wda look dark; round dark
wda look light; round light
wda look "$look"; say "the look is again $(wda look '?')"
