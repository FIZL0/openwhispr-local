# tools/device-test.sh --then THIS: the full keyboard in German and in Norwegian, in Notes: a sentence in each, with
# the keyboard's memory beside Ribbon 1, and the slide on the space bar (F36c). With the probe in the build
# (MappedFiles.swift.txt) the log also has the word lists that are mapped.
. "$root/journal/2026-12-28-F38-keyboard-records/helpers.sh"
export LC_ALL=C.UTF-8
udid=${IFIZBOX_15_UDID:-00008130-0018450C3661001C}
key_at() {  # key_at LETTER, on the letters of $keys (en, de or nb), in pixels: they are drawn, not views
  local rows x0 step y=(1790 1950 2109) r p
  case $keys in
    en) rows=(qwertyuiop asdfghjkl zxcvbnm) x0=(68 126 242) step=1159 ;;
    de) rows=(qwertzuiopü asdfghjklöä yxcvbnm) x0=(62 62 242) step=1055 ;;
    nb) rows=(qwertyuiopå asdfghjkløæ zxcvbnm) x0=(62 62 242) step=1055 ;;
  esac
  if [ "$1" = ' ' ]; then echo 590 2268; return; fi
  for r in 0 1 2; do
    p=${rows[r]%%"$1"*}
    [ "$p" = "${rows[r]}" ] || { [ $r = 2 ] && step=1159; echo $((x0[r] + ${#p} * step / 10)) "${y[r]}"; return; }
  done
}
type_keys() { local i; for ((i = 0; i < ${#1}; i++)); do ui tap $(key_at "${1:i:1}") >/dev/null; done; }
note_text() { wda text "type == 'XCUIElementTypeTextView'"; }
count() { { note_text | grep -o 'Diff means' || true; } | wc -l; }
log_lines() { { grep -aE 'OpenWhisprLocal.*(speech|full-keyboard)' "$out/syslog.log" || true; } | grep -aoE '(<NOTICE>|<ERROR>).*' | tail -"${1:-3}"; }
ours() { wda wait "name == 'fullKeyboardDictate'" 8 || fail "the full keyboard is not there"; }
has() { local t; t=$(note_text | tail -c 120); say "the note ends: $t"; case $t in *"$1"*) ;; *) shot failed-text; fail "the note has no '$1'" ;; esac; }
take() {  # take NAME: a dictation in this keyboard, and what the log says of its memory
  local n; n=$(count)
  wda key Dictate; wda seen Discard 5; sleep 8; wda key Done; sleep 5; shot "$1"; log_lines 2
  [ "$(count)" -gt "$n" ] || fail "no dictated text ($1)"
}
slide() { wda path "$1,756" "$(((${1} + $2) / 2)),756" "$2,756"; sleep 1; }
language() {  # language NAME, in the app's Settings; the next keyboard starts afresh
  open_app; wda tap "name == 'openSettings'"; sleep 1
  wda tap "label BEGINSWITH 'Language'"; sleep 1
  wda set "type == 'XCUIElementTypeSearchField'" "$1"; sleep 1
  wda tap "type == 'XCUIElementTypeButton' AND label BEGINSWITH '$1'" 8; sleep 1; shot "language-$1"
  wda stop $app; sleep 7; ios15 kill "$app.keyboard" >/dev/null 2>&1 || true
}
new() { notes; wda tap "label == 'New note'" 3 2>/dev/null || true; sleep 2; focus; pick_keyboard 'OpenWhispr Local'; ours; sleep 12; }
raw() { ui swipe 1090 1647 800 1647 || true; sleep 1; wda seen 'Mode: Raw' 2 2>/dev/null || { wda key 'Mode: Polished'; sleep 1; wda key Raw; sleep 1; }; shot pickers; }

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
pymobiledevice3 syslog live --udid "$udid" -pn OpenWhisprLocalKeyboard --label --out "$out/syslog.log" >/dev/null 2>"$out/syslog-err.log" &
syslog=$!

say "German"
language German; new; keys=de; shot 20-de; raw; type_keys ' '
type_keys 'ich habe heute nciht viel zeit für die schöne katze '; sleep 1; shot 21-de-typed
has 'habe heute nicht viel Zeit für die schöne Katze'
type_keys 'viellei'; sleep 1; shot 22-de-suggestions; type_keys ' '
take 23-de-take; take 24-de-take; sleep 5
say "a slide on the space bar: English, and back"
slide 230 130; shot 30-slide; keys=en
type_keys ' teh quick '; sleep 1; has 'the quick'; sleep 5
slide 130 230; keys=de; shot 31-slide-back
type_keys 'schön '; sleep 1; has 'schön'
ui swipe 1090 1647 800 1647 || true; sleep 1; shot 32-dictation-follows; wda seen 'Language: German' 3 || fail "dictation did not follow"

say "Norwegian"
language Norwegian; new; keys=nb; shot 40-nb
type_keys ' jeg har ikek vært på kjøkkenet i dag '; sleep 1; shot 41-nb-typed
has 'eg har ikke vært på kjøkkenet i dag'
type_keys 'selvføl'; sleep 1; shot 42-nb-suggestions; type_keys ' '
take 43-nb-take; take 44-nb-take; sleep 5
log_lines 400 >"$out/memory.txt"; cat "$out/memory.txt"
kill $syslog 2>/dev/null || true
wait $syslog 2>/dev/null || true
