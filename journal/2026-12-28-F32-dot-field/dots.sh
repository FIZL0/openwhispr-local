# A --then file for tools/device-test.sh: F26b's picture series (a dictation, undo, discard, fast taps, Reduce Motion) in
# the dark, with the system log, in which the test build says how evenly the waveform's frames came. Then a dictation with
# nothing recording the screen, for honest frame times, and pictures in the light.
#   tools/device-test.sh --wav journal/2026-12-26-F15a-keyboard-on-iphone/filler.wav \
#     --then journal/2026-12-28-F32-dot-field/dots.sh
look=$(wda look '?')
say "the iPhone's look was $look"
wda look dark
. "$root/journal/2026-12-28-F26b-flowing-bars/series.sh"

say "frame times, with nothing recording"
pymobiledevice3 syslog live --udid "${IFIZBOX_15_UDID:-00008130-0018450C3661001C}" --label --out "$out/frames.log" >/dev/null 2>"$out/frames-err.log" &
syslog=$!
open_app -testInput "$input"; sleep 1; wda tap "label == 'Debug'"; wda tap "label == 'Start session'"; sleep 3
field; use_keyboard; sleep 2
ui tap "$x" "$y"; sleep 12
ui tap "$x" "$y"; sleep 8
wda look light; sleep 1  # before the keyboard opens: one that is open keeps its colours
field; use_keyboard; sleep 2
shot light-rest
ui tap "$x" "$y"; sleep 4
shot light-listening
ui tap "$x" "$y"; sleep 6
wda look "$look"
kill $syslog 2>/dev/null || true
wait $syslog 2>/dev/null || true
grep -E 'bars (move|still)' "$out/frames.log" | tee "$out/frame-times.txt"
