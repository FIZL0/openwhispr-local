# tools/device-test.sh --then THIS: does a tap on Dictate open the app during and after Ribbon 1's first load, after
# Cancel, after a memory warning, and with each problem Ribbon 1 can have? (B13b). Without --keep: the load must be a first one.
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
# Back in Notes with the app closed and its session over.
back() { wda stop "$app"; sleep 7; clean_note; use_keyboard Mode; }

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
speech 12
sleep 14; [ "$(front)" = com.apple.mobilenotes ] || back

for problem in none notHere didNotLoad setAside memoryWarning noRoom; do
  open_app -testKeyboardProblem $problem -testKeyboardInput "$input"; sleep 1; back
  wda key Dictate; sleep 3; stays "problem $problem"; shot "20-$problem"
  if [ "$(front)" = com.apple.mobilenotes ]; then
    sleep 4; wda key Done; sleep 6; shot "21-$problem"
    say "text: $(wda text "type == 'XCUIElementTypeTextView'" || true)"
  fi
  speech 5
done
kill $syslog 2>/dev/null || true
wait $syslog 2>/dev/null || true
grep -aE '\[OpenWhisprLocal\]\[speech\]' "$out/syslog.log" > "$out/speech.log" || say "the iPhone sent no log"
cat "$out/speech.log"
if [ -n "$bad" ]; then
  say "the app was opened:$bad"
  [ "$EXPECT" = any ] || fail "Dictate opened the app"
else say "Dictate never opened the app"; fi
