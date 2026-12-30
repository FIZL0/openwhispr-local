# E3: Picture in Picture, from the app in front, on leaving it, from behind, and from the keyboard.
. "$root/common.sh"
allow_mic
stay pip
sleep 3; shot e3-front; tail_log 8
clean_note; sleep 2; shot e3-pip-over-notes
take_watch e3-take 10; sleep 5; shot e3-pip-after
sleep 60; tail_log 20
wda stop "$app"; no_app; sleep 6
say "E3 auto: starts by itself when the app is left"
stay pipauto
ui home; sleep 3; shot e3-auto-home
clean_note; sleep 2; shot e3-auto-notes; tail_log 8
wda stop "$app"; no_app; sleep 6
say "E3 asked from behind another app"
stay pipbg
clean_note
take_watch e3-bg 10; sleep 6; shot e3-bg-after; tail_log 15
wda stop "$app"; no_app; sleep 6
say "E3 from the keyboard"
open_app -spikeStay off -spikeKeyboardPiP 1 -testKeyboardInput ribbon-sample.wav; sleep 2; wda stop "$app"; no_app
ios15 kill com.ryha.openwhisprlocal.keyboard >/dev/null 2>&1 || true
clean_note; sleep 8; shot e3-keyboard; tail_log 10
open_app -spikeStay off -spikeKeyboardPiP 0; sleep 2; wda stop "$app"
