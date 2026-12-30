# E4: does a background URL task that the keyboard starts make iOS start the app unseen?
. "$root/common.sh"
url_run() {  # url_run NAME URL LEAVE_AT_ONCE
  say "E4 $1: $2"
  open_app -spikeStay off -spikeURL "$2" -testKeyboardInput ribbon-sample.wav; sleep 2; wda stop "$app"; no_app
  ios15 kill com.ryha.openwhisprlocal.keyboard >/dev/null 2>&1 || true
  sleep 2; say "before: $(date +%T)"
  clean_note
  if [ "$3" = 1 ]; then ui home; ios15 kill com.ryha.openwhisprlocal.keyboard >/dev/null 2>&1 || true; fi
  sleep 45; say "front: $(front)"; shot "e4-$1"
  ios15 ps 2>/dev/null | grep -c '"OpenWhisprLocal"' || true
  tail_log 10
  open_app -spikeStay off -spikeURL '' >/dev/null; sleep 1; wda stop "$app"
}
url_run kept https://huggingface.co/OpenWhispr/openwhispr-text-edit-2b-GGUF/resolve/c4bd05d030210d4da0389a15e17e991e0d932c1b/openwhispr-text-edit-2b-v1-Q4_K_M.gguf 0
url_run gone https://huggingface.co/OpenWhispr/openwhispr-text-edit-2b-GGUF/resolve/c4bd05d030210d4da0389a15e17e991e0d932c1b/openwhispr-text-edit-2b-v1-Q4_K_M.gguf 1
url_run loopback https://127.0.0.1:9/x 1
