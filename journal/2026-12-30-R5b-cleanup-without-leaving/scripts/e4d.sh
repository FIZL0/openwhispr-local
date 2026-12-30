# E4d: the keyboard's process ends itself right after it starts the download. Does iOS start the app?
. "$root/common.sh"
open_app -spikeStay off -spikeURL "exit:https://huggingface.co/OpenWhispr/openwhispr-text-edit-2b-GGUF/resolve/c4bd05d030210d4da0389a15e17e991e0d932c1b/openwhispr-text-edit-2b-v1-Q4_K_M.gguf" -testKeyboardInput ribbon-sample.wav; sleep 2; ui home; sleep 2
# Ended as iOS ends an app, not as a person swipes it away.
ios15 kill com.ryha.openwhisprlocal >/dev/null 2>&1 || say "no app process to kill"
ios15 kill com.ryha.openwhisprlocal.keyboard >/dev/null 2>&1 || true
timeout 80 pymobiledevice3 syslog live --udid 00008130-0018450C3661001C > "$out/syslog.txt" 2>/dev/null &
syslog=$!
sleep 4
clean_note || say "the keyboard ended itself while it was being opened, as asked"
wait $syslog || true
shot e4d
say "front: $(front)"
grep -E 'nsurlsessiond.*(openwhispr|NDSession)|Waking|_nsurlsession|OpenWhisprLocal\{|handleEventsForBackgroundURLSession' "$out/syslog.txt" | grep -E -i 'wak|launch|complet|finish|disconnect|OpenWhisprLocal\{' | head -60 || true
tail_log 8
open_app -spikeStay off -spikeURL '' >/dev/null; sleep 1; wda stop "$app"
