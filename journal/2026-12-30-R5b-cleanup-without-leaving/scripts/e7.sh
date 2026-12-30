# E7: the whole way. The app is not running; the keyboard hands its transcript over and asks iOS to start the app
# with a request to the phone itself. Does the cleaned text land, without the app ever being on screen?
. "$root/common.sh"
allow_mic
open_app -spikeStay off -spikeURL "wake:https://127.0.0.1:9/x" -testKeyboardInput ribbon-sample.wav; sleep 2; ui home; sleep 2
ios15 kill com.ryha.openwhisprlocal >/dev/null 2>&1 || say "no app process to kill"
clean_note
i=1
while [ "$i" -le 6 ]; do
  ios15 kill com.ryha.openwhisprlocal >/dev/null 2>&1 || say "no app process to kill"
  clean_note
  take_watch "e7-$i" 18
  tail_log 8
  i=$((i + 1))
done
open_app -spikeStay off -spikeURL '' >/dev/null; sleep 1; wda stop "$app"
