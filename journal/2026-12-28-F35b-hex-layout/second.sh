# A --then file for tools/device-test.sh, after states.sh with --keep: what the first run left open. Frame times with nothing
# else asked of the iPhone, a one-minute dictation that takes long to process, what VoiceOver can land on, Undo's place, a dictation
# in Safari just after leaving the test app (iOS then may take the keyboard's process to be in the background), and no Full Access.
#   ffmpeg -stream_loop 7 -i journal/2026-12-26-F15a-keyboard-on-iphone/filler.wav -c copy long.wav
#   tools/device-test.sh --keep --wav long.wav --then THIS
eval "$(sed -n '/^address()/,/^names()/p' "$root/journal/2026-12-28-F35b-hex-layout/states.sh")"
look=$(wda look '?')
wda look dark; sleep 1
pymobiledevice3 syslog live --udid "${IFIZBOX_15_UDID:-00008130-0018450C3661001C}" -pn OpenWhisprLocalKeyboard --label --out "$out/syslog.log" >/dev/null 2>"$out/syslog-err.log" &
syslog=$!
session; field; names rest
at Dictate; dictate="$X $Y"
ui tap $dictate; sleep 2; names listening; at Done; done_at="$X $Y"
sleep 60; ui tap $done_at; for n in 1 2 3 4 5 6 7 8; do shot long-$n; done
wda seen Undo 40; shot undo; names undo
for n in 1 2 3; do say "quiet $n"; sleep 6; ui tap $dictate; sleep 12; ui tap $done_at; done
sleep 8
say "Safari, straight from the test app"
address; use_keyboard; sleep 1; shot safari-rest
wda key Dictate; sleep 2; for n in 1 2 3; do shot safari-listening-$n; done
wda key Done; shot safari-processing; sleep 8; shot safari-inserted
kill $syslog 2>/dev/null || true
wait $syslog 2>/dev/null || true
grep -aE 'OpenWhisprLocal.*dots' "$out/syslog.log" | grep -av 'heard ' | cut -d: -f2- >"$out/dots.log" || true
cat "$out/dots.log"
grep -aE '\{RenderBox\}' "$out/syslog.log" | cut -c12-200 | tail -5 || true
say "without Full Access"
for try in 1 2 3 4 5; do
  wda stop com.apple.Preferences; ui open "App-prefs:$app"; sleep 2
  if wda tap "name == 'KEYBOARDS'" 5 2>/dev/null; then break; fi
done
wda off "type == 'XCUIElementTypeSwitch' AND label CONTAINS 'Full Access'"; sleep 1
wda stop com.apple.Preferences
open_app; wda tap "name == 'tryField'"; use_keyboard 'Open Settings'; sleep 1; shot full-access; names full-access
wda look "$look"
