# tools/device-test.sh --keep --wav test.wav --then THIS: Polished by Text Edit 0.8B in the dictation keyboard, with the app
# closed (F46). test.wav: said-short.txt, 1.5 s quiet, said-long.txt at --length-scale 1.35 (piper-tts, en_US-lessac-medium,
# 16 kHz, 104 s). It downloads Ribbon 1 and Text Edit 0.8B unless they are there. ONLY="kill long" runs those parts only.
. "$root/journal/2026-12-28-F38-keyboard-records/helpers.sh"
udid=${IFIZBOX_15_UDID:-00008130-0018450C3661001C}
part() { [ -z "${ONLY:-}" ] || case " $ONLY " in *" $1 "*) ;; *) false ;; esac; }
# Our own log lines, short; the newest N.
speech() { { grep -a 'OpenWhisprLocal\]\[speech\]' "$out/syslog.log" || true; } | sed -E 's/^[0-9-]+ ([0-9:.]{12})[0-9]* .*\[([0-9]+)\] <[A-Z]+>: /\1 \2 /; s/ \[OpenWhisprLocal\]\[speech\]//' | tail -"${1:-12}"; }
note_text() { local t; t=$(wda text "type == 'XCUIElementTypeTextView'" || { sleep 3; wda text "type == 'XCUIElementTypeTextView'"; }); [ "$t" = Note ] || printf '%s\n' "$t"; }
ready() { wda wait "name == 'status $1' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" "$2"; }
download() { ready "$2" 4 2>/dev/null || { say "downloading $1"; wda tap "label == 'Download $1'"; ready "$2" 1800; }; }
# The app's own process must be gone, and its session's heartbeat run out.
closed() { wda stop "$app"; sleep 7; ios15 kill "$app" >/dev/null 2>&1 || true; app_closed; }
option() { open_app -testKeyboardInput test-input.wav "$@"; sleep 1; closed; }
full() { open_app; wda tap "name == 'openSettings'"; sleep 1; wda "$1" "type == 'XCUIElementTypeSwitch' AND name == 'usesFullKeyboard'"; sleep 1; closed; }
fresh() { ios15 kill --process=OpenWhisprLocalKeyboard >/dev/null 2>&1 || true; sleep 1; }
keyboard() { pick_keyboard 'OpenWhispr Local'; sleep 2; }
clean_note() {
  wda launch com.apple.mobilenotes; sleep 2; wda tap "label == 'Done'" 2 2>/dev/null || true
  wda tap "label == 'New note'" 5 2>/dev/null || wda tap "label == 'New Note'" 3; sleep 2; focus
  wda seen Dictate 2 2>/dev/null || keyboard
  wda seen Dictate 8 || { pick_keyboard English; keyboard; wda seen Dictate 8; }
}
take() { wda key Dictate; sleep "$1"; wda key Done; }
cleaned() { case $1 in *[Uu]m,*|*[Uu]h,*|*Tuesday*) fail "not cleaned up: $1" ;; *Wednesday*'final report'*) ;; *) fail "the text is not there: '$1'" ;; esac; }

wda launch "$app"; wda tap "name == 'setupLater'" 5 2>/dev/null || true
open_app; wda tap "name == 'openSettings'"; sleep 1; wda tap "label BEGINSWITH 'Models'"; sleep 1
download 'Ribbon 1' ribbon-1
download 'Text Edit 0.8B' openwhispr-text-edit-0.8b-v1-q8_0
open_app; wda tap "label == 'Debug'"; wda tap "label == 'Start session'"
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 4 2>/dev/null || true
sleep 2
pymobiledevice3 syslog live --udid "$udid" -pn OpenWhisprLocalKeyboard --label --out "$out/syslog.log" >/dev/null 2>"$out/syslog-err.log" &
syslog=$!
full on; option

if part starts; then
  for i in 1 2 3 4 5; do
    say "fresh keyboard $i"
    fresh; clean_note
    # The first after an install loads Ribbon 1 for 12 s: the second take of it is Text Edit's.
    if [ $i = 1 ]; then take 6; sleep 8; say "while Ribbon 1 loads: $(note_text)"; sleep 12; clean_note; fi
    take 7; sleep 0.3; shot "1$i-cleaning"; sleep 7
    text=$(note_text); say "text: $text"; cleaned "$text"
  done
  shot 19-cleaned; speech 100 | grep -v 'memory peak'
fi

if part again; then
  say "three takes, one right after the other"
  clean_note; for i in 1 2 3; do take 7; sleep 4; done; sleep 3; say "text: $(note_text)"; speech 14 | grep -v 'memory peak'
fi

if part hide; then
  say "hidden while it is cleaned up, and back"
  clean_note; take 7; sleep 0.7; ui home; sleep 3; wda launch com.apple.mobilenotes; sleep 1; focus
  wda seen Dictate 2 2>/dev/null || keyboard; sleep 6
  text=$(note_text); say "text: $text"; cleaned "$text"; speech 8
fi

if part kill; then
  say "killed in the middle of the cleanup"
  option -testKeyboardCleanup dies; clean_note
  before=$(ios15 ps 2>/dev/null | grep -o '"Pid":[0-9]*[^}]*OpenWhisprLocalKeyboard"' | head -1 || true)
  take 7; sleep 2.5; shot 30-killed; focus; wda seen Dictate 2 2>/dev/null || keyboard; sleep 3; shot 31-back
  text=$(note_text); say "text: $text"; speech 12
  case $text in *Um,*Tuesday*Wednesday*'final report'*) ;; *) fail "the raw text is not there" ;; esac
  [ -z "$(files)" ] || fail "the recording is still there"
  option -testKeyboardCleanup works; clean_note; take 7; sleep 7; text=$(note_text); say "the next one: $text"; cleaned "$text"
fi

if part long; then
  say "a take of about 2 minutes"
  clean_note; take 105; sleep 2; shot 40-long-cleaning; sleep 25; note_text > "$out/long.txt"; wc -w "$out/long.txt"; cat "$out/long.txt"; speech 6; shot 41-long
fi

if part bar; then
  say "the dictate bar, with the full keyboard off"
  full off; fresh; clean_note; take 7; sleep 0.3; shot 50-bar-cleaning; shot 51-bar-cleaning; sleep 6
  text=$(note_text); say "text: $text"; cleaned "$text"; speech 8
  full on
fi
kill $syslog 2>/dev/null || true
wait $syslog 2>/dev/null || true
speech 10000 > "$out/speech.log"
say "highest memory of each keyboard:"; sed -nE 's/^[0-9:.]+ ([0-9]+) memory peak ([0-9.]+) MB.*/\1 \2/p' "$out/speech.log" | sort -k1,1n -k2,2g | awk '{a[$1]=$2} END {for (p in a) print p, a[p] " MB"}'
