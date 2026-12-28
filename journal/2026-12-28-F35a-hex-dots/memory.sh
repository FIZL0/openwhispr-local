# A --then file for tools/device-test.sh, for a throwaway build that says the keyboard's memory around a tap on Dictate and
# leaves the haptic out of every second dictation (README.md, "Memory"). Four dictations of the test speech, then one of
# the room with the real microphone, discarded, for the rate of its messages. After dots.sh with --keep: Ribbon 1 is there.
#   tools/device-test.sh --keep --wav /tmp/pauses.wav --then journal/2026-12-28-F35a-hex-dots/memory.sh
look=$(wda look '?')
pymobiledevice3 syslog live --udid "${IFIZBOX_15_UDID:-00008130-0018450C3661001C}" -pn OpenWhisprLocalKeyboard --label --out "$out/syslog.log" >/dev/null 2>"$out/syslog-err.log" &
syslog=$!
ready() {  # OPEN_APP ARGS
  open_app "$@"; sleep 1; wda tap "label == 'Debug'"; wda tap "label == 'Start session'"
  wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 3 2>/dev/null || true
  sleep 3; wda tap "name == 'BackButton'"; sleep 1
  wda tap "name == 'tryField'"; use_keyboard; wda key Raw; sleep 1
  wda keyat Dictate >"$out/at.txt"; read -r x y <"$out/at.txt"
  x=$(python3 -c "print(round($x * 3))"); y=$(python3 -c "print(round($y * 3))")
}
tap() { echo "$1 $(date +%s%3N)" >>"$out/taps.txt"; ui tap "$x" "$y"; }
ready -testInput "$input"
for n in 1 2 3 4; do tap dictate$n; sleep 8; tap stop$n; sleep 6; done
for now in dark light; do  # loud speech, for the pictures
  wda look $now; sleep 1; ready -testInput "$input"
  tap $now; sleep 3; for n in 1 2 3 4 5 6; do shot speech-$now-$n; done; tap stop-$now; sleep 5
done
wda look "$look"
say "the real microphone"
ready
tap microphone; sleep 8; wda key Discard; sleep 2
kill $syslog 2>/dev/null || true
wait $syslog 2>/dev/null || true
grep -aE 'OpenWhisprLocal.*dots' "$out/syslog.log" >"$out/dots.log"
grep -avE 'heard ' "$out/dots.log"
