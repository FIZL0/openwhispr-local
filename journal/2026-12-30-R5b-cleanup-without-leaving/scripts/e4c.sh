# E4c: the same, the keyboard gone at once, with the iPhone's system log beside it.
. "$root/common.sh"
open_app -spikeStay off -spikeURL "https://huggingface.co/OpenWhispr/openwhispr-text-edit-2b-GGUF/resolve/c4bd05d030210d4da0389a15e17e991e0d932c1b/openwhispr-text-edit-2b-v1-Q4_K_M.gguf" -testKeyboardInput ribbon-sample.wav; sleep 2; wda stop "$app"; no_app
ios15 kill com.ryha.openwhisprlocal.keyboard >/dev/null 2>&1 || true
timeout 90 pymobiledevice3 syslog live --udid 00008130-0018450C3661001C > "$out/syslog.txt" 2>/dev/null &
syslog=$!
sleep 4
clean_note
ui home; ios15 kill com.ryha.openwhisprlocal.keyboard >/dev/null 2>&1 || true
wait $syslog || true
grep -E 'openwhisprlocal.spike.bg|handleEventsForBackgroundURLSession' "$out/syslog.txt" | grep -v ' wda' | head -60 > "$out/syslog-bg.txt" || true
wc -l "$out/syslog.txt" "$out/syslog-bg.txt"
tail_log 6
open_app -spikeStay off -spikeURL '' >/dev/null; sleep 1; wda stop "$app"
