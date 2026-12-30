# E5: what the phone draws with the screen locked, in each way of staying, and whether silence lasts.
. "$root/common.sh"
locked() {  # locked NAME: the screen off, then four minutes of power samples
  local i
  ui lock-button; sleep 45
  : > "$out/power-$1.txt"
  for i in 0 1 2 3 4 5 6 7 8; do
    still_ours
    python3 -I "$root/power.py" >> "$out/power-$1.txt"
    [ $i = 8 ] || sleep 30
  done
  say "power $1: $(head -1 "$out/power-$1.txt") -> $(tail -1 "$out/power-$1.txt")"
  ui wake; sleep 2
}
wda stop "$app"; no_app; ui home; locked nothing
open_app -testKeyboardInput ribbon-sample.wav -testKeyboardCleanup missing -spikeStay silent; sleep 3; ui home; locked silent
tail_log 12
say "after the locked minutes: is the silent app still there for a take?"
clean_note
take_watch e5-after-lock 10; tail_log 12
wda stop "$app"; no_app; sleep 6
open_app -spikeStay mic; sleep 2; wda stop "$app"; no_app; sleep 6
clean_note; no_app; take_watch e5-mic-trip 8; sleep 3; locked mic
tail_log 8
wda stop "$app"; no_app
open_app -spikeStay off; sleep 2; wda stop "$app"
ui home; locked nothing-again
