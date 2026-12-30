# E2: the cleanup trip also turns the microphone on (a session), so the next takes are the app's, in the background.
. "$root/common.sh"
allow_mic
stay mic
ui home; sleep 2
clean_note
say "E2 take 1: the trip"
take_watch e2-1 10; sleep 8
say "E2 take 2: a session is live"
take_watch e2-2 10; sleep 3; take_watch e2-3 10
tail_log 30
app_log; grep -h 'session\|cleaned\|memory' "$out"/app-log.txt | tail -20
say "E2b: the trip with the real microphone: what the person sees"
wda stop "$app"; no_app; sleep 8
open_app -testKeyboardInput ribbon-sample.wav -testKeyboardCleanup missing -spikeStay mic; sleep 2
wda stop "$app"; no_app; sleep 6
clean_note; no_app
take_watch e2-realmic 10; sleep 4; shot e2-realmic-dot
ui home; sleep 3; shot e2-realmic-home
sleep 20; tail_log 20
# the session ends
open_app -spikeStay off; sleep 2; wda stop "$app"
