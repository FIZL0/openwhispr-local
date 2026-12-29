# tools/device-test.sh --then THIS: from Company to an email address in Contacts while the emoji panel, or its search, is
# open. The email field takes no emoji, so the letters come back (F36a1). No contact is saved.
. "$root/journal/2026-12-28-F38-keyboard-records/helpers.sh"
. "$root/journal/2026-12-29-F36-full-keyboard/keys.sh"
emoji_key="${EMOJI_KEY:-228 2268}"
ours() { wda wait "name == 'fullKeyboardDictate'" 8 || fail "the full keyboard is not there"; }
wda launch "$app"; wda tap "name == 'setupLater'" 5 2>/dev/null || true
open_app; wda tap "name == 'openSettings'"; sleep 1
wda on "type == 'XCUIElementTypeSwitch' AND name == 'usesFullKeyboard'"; sleep 1
wda stop $app; sleep 7; ios15 kill "$app.keyboard" >/dev/null 2>&1 || true
contacts() {  # Contacts, with no draft of a contact: it keeps one that was left open
  wda stop com.apple.MobileAddressBook; wda launch com.apple.MobileAddressBook; sleep 3
  if wda seen 'Turn on Dictation' 1 2>/dev/null; then ui tap 137 1370 >/dev/null; sleep 1; fi  # iOS's own offer: closed
  if wda seen 'Unsaved Draft' 1 2>/dev/null || wda seen 'New Contact' 1 2>/dev/null; then
    ui tap 113 290 >/dev/null; sleep 1; wda tap "label BEGINSWITH 'Discard'" 4 2>/dev/null || true; sleep 2
  fi
  ! wda seen 'Unsaved Draft' 1 2>/dev/null || fail "Contacts still has a draft"
}
for from in panel search; do
  say "a new contact, from the $from"
  contacts
  wda wait "type == 'XCUIElementTypeButton' AND (name == 'Add' OR label == 'Add')" 2 2>/dev/null || { wda tap "label == 'All Contacts'" 4; sleep 2; }
  wda tap "type == 'XCUIElementTypeButton' AND (name == 'Add' OR label == 'Add')" 8; sleep 2
  # Scrolling puts the keyboard away, so both fields are brought above it first: Company, and an empty Email.
  ui swipe 590 1350 590 750 >/dev/null; sleep 2
  wda tap "label == 'add email'" 5; sleep 2
  ui swipe 590 700 590 950 >/dev/null; sleep 2
  wda tap "type == 'XCUIElementTypeTextField' AND (label == 'Company' OR value == 'Company')" 5; sleep 2
  wda wait "name == 'fullKeyboardDictate'" 5 2>/dev/null || pick_keyboard 'OpenWhispr Local'; ours; sleep 1
  ui tap $emoji_key >/dev/null; sleep 1; wda seen 'Search emoji' 5 || fail "no emoji panel in Company"
  [ $from = panel ] || { wda key 'Search emoji'; sleep 1; }
  shot "60-$from-company"
  wda tap "type == 'XCUIElementTypeTextField' AND (label CONTAINS[c] 'email' OR value == 'Email')" 5; sleep 2; shot "61-$from-email"
  if [ $from = search ]; then wda key 'Close search'; sleep 1; shot "62-$from-closed"; fi
  ours; ! wda seen 'Search emoji' 2 2>/dev/null || fail "the emoji panel is still there in the email field"
done
contacts; shot 70-no-draft
wda stop com.apple.MobileAddressBook
