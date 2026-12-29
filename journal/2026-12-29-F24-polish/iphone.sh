# A --then file for tools/device-test.sh: every keyboard state and the main screens on the test iPhone, light and dark,
# with real states. It downloads Ribbon 1 (0.6 GB) unless an earlier --keep left it there, and puts the iPhone's look back.
#   tools/device-test.sh --keep --wav journal/2026-12-26-F15a-keyboard-on-iphone/filler.wav --then THIS
. "$root/journal/2026-12-29-F36-full-keyboard/keys.sh"
look=$(wda look '?'); say "the iPhone's look was $look"
back() { wda tap "name == 'BackButton'"; sleep 1; }
names() { ui source >"$out/$1.xml"; }
allow() { wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 3 2>/dev/null || true; }
full() {  # full on|off, in the app's Settings; the next keyboard starts afresh
  open_app; wda tap "name == 'openSettings'"; sleep 1
  wda "$1" "type == 'XCUIElementTypeSwitch' AND name == 'usesFullKeyboard'"; sleep 1
  wda stop $app; sleep 7; ios15 kill "$app.keyboard" >/dev/null 2>&1 || true
}
session() {
  open_app -testInput "$input"; sleep 1
  wda tap "name == 'openDebug'"; wda tap "label == 'Start session'"; allow; sleep 3; shot "$now-debug"; back
}

say "the app's screens"
wda look light; wda launch "$app"; sleep 3; shot light-setup
wda tap "name == 'setupLater'" 5; sleep 1; shot light-home-nothing
wda tap "name == 'openSettings'"; sleep 1; shot light-settings; wda tap "label BEGINSWITH 'Models'"; sleep 1; shot light-models
if wda wait "label == 'Download Ribbon 1'" 4 2>/dev/null; then wda tap "label == 'Download Ribbon 1'"; sleep 6; shot light-models-downloading; fi
wda wait "name == 'status ribbon-1' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" 1500
wda launch "$app"; sleep 2; for row in openMeetings openRecent; do wda tap "name == '$row'"; sleep 1; shot "light-$row"; back; done
wda look dark; sleep 1; wda launch "$app"; sleep 2; shot dark-home
for row in openMeetings openRecent openSettings; do wda tap "name == '$row'"; sleep 1; shot "dark-$row"; back; done

for now in light dark; do
  say "the dictate bar, $now"
  wda look $now; sleep 1; session
  wda tap "name == 'tryField'"; use_keyboard; sleep 1; shot $now-bar-rest; names $now-bar-rest
  wda key 'Mode: Polished'; sleep 1; shot $now-bar-mode; wda key Raw; sleep 1
  wda key 'Language: Auto-detect'; sleep 1; shot $now-bar-language; names $now-bar-language
  wda key 'More languages…'; sleep 1; shot $now-bar-more; names $now-bar-more; wda key Close; sleep 1
  wda key Dictate; sleep 5; shot $now-bar-listening; names $now-bar-listening
  wda key Done; for n in 1 2 3; do shot $now-bar-processing-$n; done
  wda seen Undo 20; shot $now-bar-undo; names $now-bar-undo
  say "inserted: $(wda text "name == 'tryField'")"
  wda key 'Mode: Raw'; sleep 1; wda key Polished; sleep 1
done
say "the first dictation of a session: the app opens and goes back"
wda look light; wda stop $app; sleep 7
ui launch com.apple.mobilenotes; sleep 2; wda tap "label == 'New note'" 3 2>/dev/null || true; sleep 2
wda wait "name == 'Next keyboard'" 3 2>/dev/null || { ui tap 590 500; sleep 2; }
use_keyboard; wda key Dictate; for n in 1 2 3 4 5; do shot trip-$n; done; sleep 6
wda key Done 2>/dev/null || true; sleep 5; shot trip-after

say "the full keyboard"
full on
for now in light dark; do
  wda look $now; sleep 1; session; wda tap "name == 'tryField'"; sleep 1
  wda wait "name == 'fullKeyboardDictate'" 5 2>/dev/null || pick_keyboard 'OpenWhispr Local'
  wda wait "name == 'fullKeyboardDictate'" 8; sleep 1; shot $now-full-rest; names $now-full-rest
  ui swipe 1090 1647 800 1647 || true; sleep 1; shot $now-full-pickers; names $now-full-pickers; wda key Close; sleep 1
  wda key Dictate; sleep 5; shot $now-full-listening; wda key Done; sleep 6; shot $now-full-after
done
full off
wda look light

say "without Full Access"
for try in 1 2 3 4 5; do
  wda stop com.apple.Preferences; ui open "App-prefs:$app"; sleep 2
  if wda tap "name == 'KEYBOARDS'" 5 2>/dev/null; then break; fi
done
wda off "type == 'XCUIElementTypeSwitch' AND label CONTAINS 'Full Access'"; sleep 1; wda stop com.apple.Preferences
open_app; wda tap "name == 'tryField'"; use_keyboard 'Open Settings'; sleep 1; shot light-bar-no-access; names light-bar-no-access
wda look "$look"; say "the look is again $(wda look '?')"
