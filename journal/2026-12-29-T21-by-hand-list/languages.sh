# tools/device-test.sh --then THIS: the full keyboard in Spanish, French, Italian, Polish and Portuguese, in Notes (F36c's
# check on the "Try these by hand" list). Each sentence has a word typed without its accent, or with two letters
# swapped, that autocorrect should put right. No dictation, so no speech model is downloaded.
. "$root/journal/2026-12-28-F38-keyboard-records/helpers.sh"
export LC_ALL=C.UTF-8
key_at() {  # key_at LETTER, on the letters of $keys, in pixels: they are drawn, not views
  local rows x0 y=(1790 1950 2109) r p
  case $keys in
    es) rows=(qwertyuiop asdfghjklñ zxcvbnm) x0=(68 68 242) ;;
    fr) rows=(azertyuiop qsdfghjklm "wxcvbn'") x0=(68 68 242) ;;
    *) rows=(qwertyuiop asdfghjkl zxcvbnm) x0=(68 126 242) ;;
  esac
  if [ "$1" = ' ' ]; then echo 590 2268; return; fi
  for r in 0 1 2; do
    p=${rows[r]%%"$1"*}
    [ "$p" = "${rows[r]}" ] || { echo $((x0[r] + ${#p} * 1159 / 10)) "${y[r]}"; return; }
  done
  fail "no key for '$1' in $keys"
}
type_keys() { local i; for ((i = 0; i < ${#1}; i++)); do ui tap $(key_at "${1:i:1}") >/dev/null; done; }
note_text() { wda text "type == 'XCUIElementTypeTextView'"; }
language() {  # language NAME, in the app's Settings; the next keyboard starts afresh
  open_app; wda tap "name == 'openSettings'"; sleep 1
  wda tap "label BEGINSWITH 'Language'"; sleep 1
  wda set "type == 'XCUIElementTypeSearchField'" "$1"; sleep 1
  wda tap "type == 'XCUIElementTypeButton' AND label BEGINSWITH '$1'" 8; sleep 1
  wda stop $app; sleep 7; ios15 kill "$app.keyboard" >/dev/null 2>&1 || true
}
failed=''
sentence() {  # sentence CODE NAME TYPED WANTED: all five are tried, and a wrong one fails the run at the end
  local got
  keys=$1
  say "$2"
  language "$2"
  notes; wda tap "label == 'New note'" 3 2>/dev/null || true; sleep 2; focus
  pick_keyboard 'OpenWhispr Local'
  wda wait "name == 'fullKeyboardDictate'" 8 || fail "the full keyboard is not there"
  sleep 8; shot "$1-1-keys"
  type_keys " $3 "; sleep 1; shot "$1-2-typed"
  got=$(note_text | tail -c 160)
  say "$1 typed:  $3"
  say "$1 note:   $got"
  # Without the first letter: the keyboard may or may not start the sentence with a capital.
  case $got in *"${4:1}"*) say "$1 passed" ;; *) say "$1 WRONG, wanted: $4"; failed="$failed $1" ;; esac
}

say "the setting"
wda launch "$app"; wda tap "name == 'setupLater'" 5 2>/dev/null || true
open_app; wda tap "name == 'openSettings'"; sleep 1
wda on "type == 'XCUIElementTypeSwitch' AND name == 'usesFullKeyboard'"; sleep 1

sentence es Spanish 'mañana tambien vamos a comer en casa' 'mañana también vamos a comer en casa'
sentence fr French "je suis tres content d'etre avec vous" 'je suis très content d’être avec vous'
sentence it Italian 'non so perche oggi sono molto stanco' 'non so perché oggi sono molto stanco'
sentence pl Polish 'dziekuje bardzo za pomoc i milego dnia' 'dziękuję bardzo za pomoc i miłego dnia'
sentence pt Portuguese 'voce nao precisa fazer isso hoje' 'você não precisa fazer isso hoje'
[ -z "$failed" ] || fail "wrong text in:$failed"
