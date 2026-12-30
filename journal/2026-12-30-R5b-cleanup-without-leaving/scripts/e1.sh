# E1: silence on the speaker keeps the app; later takes are handed over without opening it.
. "$root/common.sh"
allow_mic
say "warm-up trip (the first after an install)"
stay off; wda stop "$app"; no_app; sleep 3; clean_note; take_watch e1-warmup 6; sleep 8
stay silent
wda stop "$app"; no_app; sleep 3
clean_note; no_app
say "E1 take 1: the app is not running"
take_watch e1-1 10; sleep 8
say "E1 take 2: the app is behind, silent"
take_watch e1-2 10; sleep 8
tail_log 30
say "E1 take 3: after 3 minutes on the home screen"
ui home; sleep 180
clean_note
take_watch e1-3 10; sleep 5
tail_log 30
say "E1 real microphone take in the keyboard: does the silent app survive it"
open_app -testKeyboardInput '' -testKeyboardCleanup missing -spikeStay silent; sleep 3
clean_note
wda key Dictate; sleep 1; shot e1-realmic-recording; sleep 10; wda key Done; sleep 8; shot e1-realmic-after
sleep 40
tail_log 30
open_app -testKeyboardInput ribbon-sample.wav -testKeyboardCleanup missing; sleep 2
clean_note
take_watch e1-4 10; sleep 5
tail_log 30
