# tools/device-test.sh --then THIS: does a tap on Dictate open the app during and after Ribbon 1's first load, after
# Cancel, after a memory warning, and with each problem Ribbon 1 can have? (B13b). Without --keep: the load must be a first one.
# Then the three things that must still open the app, each with its reason in the log (B13b1).
# EXPECT=stays (default) fails when the app opens; EXPECT=any only reports, for the run before the fix.
. "$root/journal/2026-12-28-F38-keyboard-records/helpers.sh"
udid=${IFIZBOX_15_UDID:-00008130-0018450C3661001C}
EXPECT=${EXPECT:-stays}
bad='' opened=0
speech() { { grep -aE '\[OpenWhisprLocal\]\[speech\]' "$out/syslog.log" || true; } | tail -"${1:-3}"; }
clean_note() { wda launch com.apple.mobilenotes; sleep 2; wda tap "label == 'Done'" 2 2>/dev/null || true; wda tap "label == 'New note'" 5 2>/dev/null || wda tap "label == 'New Note'" 3; sleep 2; focus; }
raw_mode() { wda seen 'Mode: Raw' 2 2>/dev/null || { wda key 'Mode: Polished'; sleep 1; wda key Raw; sleep 1; }; }
warn() { pymobiledevice3 notification post --udid "$udid" com.ryha.openwhisprlocal.test.memory-warning; }
# By position: WebDriverAgent takes longer to find them than the load takes. Dictate, and Done in the same place.
main_button() { ui tap 1035 2097; }
cancel_button() { ui tap 94 2097; }
stays() {  # stays WHAT: after a tap on Dictate
  # The app may have gone back to Notes by itself already, so the keyboard's log decides, not only what is in front.
  local now all; now=$(front)
  all=$(grep -acF 'Dictate opens the app' "$out/syslog.log" || true)
  say "$1: in front is $now, the app was opened $((all - opened)) times"
  [ "$now" = com.apple.mobilenotes ] && [ "$all" = "$opened" ] || bad="$bad [$1]"
  opened=$all
}
opens() {  # opens WHAT REASON: the tap on Dictate must have opened the app, and the keyboard must have logged REASON
  local all line; all=$(grep -acF 'Dictate opens the app' "$out/syslog.log" || true)
  line=$(grep -aF 'Dictate opens the app' "$out/syslog.log" | tail -1 || true)
  say "$1: the app was opened $((all - opened)) times: ${line##*NOTICE>: }"
  [ "$all" = $((opened + 1)) ] && case $line in *"$2"*) true ;; *) false ;; esac || bad="$bad [$1 did not open the app for $2]"
  opened=$all
}
loads() { grep -acF 'Ribbon 1 loaded in' "$out/syslog.log" || true; }
wait_load() {  # wait_load N: until the log has more than N loads
  local end=$((SECONDS + 40))
  until [ "$(loads)" -gt "$1" ]; do [ $SECONDS -lt $end ] || { bad="$bad [no load of Ribbon 1 in 40 s]"; return 0; }; sleep 0.5; done
}
has_text() {  # has_text WHAT: the note has the words of ribbon-sample.wav. An empty note reads as "Note".
  local text='' end=$((SECONDS + 25))
  while [ $SECONDS -lt $end ]; do
    text=$(wda text "type == 'XCUIElementTypeTextView'" 3 2>/dev/null || true)
    case $text in ''|Note) sleep 1 ;; *) break ;; esac
  done
  say "$1, text: $text"
  case $text in *'what is net new'*) ;; *) bad="$bad [not the take's text: $1]" ;; esac
}
# Back in Notes with the app closed and its session over.
back_once() { wda stop "$app"; sleep 7; clean_note; use_keyboard Mode; }
# WebDriverAgent drops a touch now and then, and nothing is tested yet here: once more then.
back() { (back_once) || { say "back in Notes: once more"; back_once; }; }

pymobiledevice3 syslog live --udid "$udid" -pn OpenWhisprLocalKeyboard --label --out "$out/syslog.log" >/dev/null 2>"$out/syslog-err.log" &
syslog=$!

say "Raw, while there is no Ribbon 1 yet"
open_app; wda tap "name == 'tryField'"; use_keyboard Mode; raw_mode
pick_keyboard English  # Notes opens with the last one, and the load must not start before the take

say "Ribbon 1 and the microphone"
wda launch "$app"; wda tap "name == 'setupLater'" 5 2>/dev/null || true
open_app; wda tap "name == 'openSettings'"; sleep 1; wda tap "label BEGINSWITH 'Models'"; sleep 1
wda tap "label == 'Download Ribbon 1'"
wda wait "name == 'status ribbon-1' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" 900
open_app; wda tap "label == 'Debug'"; wda tap "label == 'Start session'"
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 4 2>/dev/null || true
sleep 2; wda stop "$app"; sleep 7

say "the first load, with the real microphone"
clean_note; app_closed
pick_keyboard 'OpenWhispr Local'; date '+%T.%N keyboard picked'; sleep 0.5
main_button; date '+%T.%N Dictate'; sleep 1.5; stays "during the first load"; main_button; sleep 0.3; cancel_button; date '+%T.%N Cancel'
sleep 0.5; main_button; sleep 1; stays "after Cancel, during the first load"; date '+%T.%N second take'
main_button; sleep 0.3; cancel_button
warn; date '+%T.%N memory warning'; sleep 0.5; main_button; sleep 1.5; stays "after a memory warning in the first load"; shot 10-after-warning
before=$(loads)
[ "$before" -gt 0 ] || wait_load 0
date '+%T.%N Ribbon 1 loaded'; sleep 1; main_button; sleep 3  # ends the take: only now the warning takes the model away
main_button; sleep 1.5; stays "in the same keyboard, once Ribbon 1 had loaded after the warning"; shot 11-loaded-after-warning
main_button; sleep 4
main_button; sleep 1.5; main_button; sleep 0.1; cancel_button; date '+%T.%N Cancel'; sleep 0.5
main_button; sleep 1.5; stays "after Cancel, once the first load was done"; shot 12-after-cancel
main_button; sleep 4
speech 14
[ "$(front)" = com.apple.mobilenotes ] || back

for problem in none notHere didNotLoad setAside memoryWarning noRoom; do
  open_app -testKeyboardProblem $problem -testKeyboardInput "$input"; sleep 1; back
  wda key Dictate; sleep 3; stays "problem $problem"; shot "20-$problem"
  if [ "$(front)" = com.apple.mobilenotes ]; then
    sleep 4; wda key Done; has_text "problem $problem"; shot "21-$problem"
  fi
  speech 2
done

say "a memory warning in a keyboard that has Ribbon 1 loaded, and a tap right after it"
open_app -testKeyboardProblem none; sleep 1; back
sleep 2; warn; sleep 0.5; wda key Dictate; sleep 3; stays "after a memory warning with Ribbon 1 loaded"
sleep 4; wda key Done; has_text "after a memory warning with Ribbon 1 loaded"; speech 3

say "what must still open the app"
open_app -testKeyboardProblem lowMemory; sleep 1; back
wda key Dictate; sleep 5; opens "under 32 MB free" "lowMemory(20)"; shot 30-lowMemory
open_app -testKeyboardProblem shutMicrophone; sleep 1; back
wda key Dictate; sleep 7; opens "a microphone that does not open" "no microphone after 3.0 s"; shot 31-shutMicrophone
open_app -testKeyboardProblem didNotLoad -testKeyboardSpeech ribbon; sleep 1; back
sleep 1; wda key Dictate; sleep 5; opens "neither Ribbon 1 nor Apple" "didNotLoad"; shot 32-neither
wda stop "$app"
kill $syslog 2>/dev/null || true
wait $syslog 2>/dev/null || true
grep -aE '\[OpenWhisprLocal\]\[speech\]' "$out/syslog.log" > "$out/speech.log" || say "the iPhone sent no log"
cat "$out/speech.log"
if [ -n "$bad" ]; then
  say "not as it should be:$bad"
  [ "$EXPECT" = any ] || fail "Dictate opened the app, or another check failed"
else say "Dictate never opened the app where it must not"; fi
