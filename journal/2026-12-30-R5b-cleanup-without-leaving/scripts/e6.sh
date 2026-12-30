# E6: a long take on the keyboard's real microphone interrupts the silent app. Is it still there afterwards?
. "$root/common.sh"
allow_mic
open_app -testKeyboardInput '' -testKeyboardCleanup missing -spikeStay silent; sleep 3
clean_note
wda key Dictate; sleep 150; wda key Done; sleep 10; shot e6-after
tail_log 20
sleep 30
open_app -testKeyboardInput ribbon-sample.wav -testKeyboardCleanup missing; sleep 3; ui home
sleep 1
tail_log 6
