# A --then file, on its own or as EXTRA of iphone.sh, whose functions it uses: a transcription that never returns
# (-testSpeechHangs), the dictation after it, and the kept recording tried again in Recent.
say "a transcription that never returns"
open_app -testInput "$input" -testSpeechHangs; notes; wda seen Polished 3 2>/dev/null || use_keyboard; main; tap_if Open; sleep 9
n=$(count 'error transcriptionFailed')
main; say "hang: Stop at $(date +%T)"; sleep 4; shot hang-4-s-after-stop
end=$((SECONDS + 130))
until [ "$(count 'error transcriptionFailed')" -gt "$n" ]; do [ $SECONDS -lt $end ] || fail "it still hangs"; sleep 0.3; done
shot hang-says-so; say "hang: said so at $(date +%T)"
sleep 4; main; sleep 8; stop_and_wait after-hang

say "the recording in Recent"
ui launch "$app"; sleep 1
wda tap "name == 'openRecent'" 3 2>/dev/null || { open_app; wda tap "name == 'openRecent'"; }
sleep 1; shot recent-recording
wda tap "name == 'retryRecording'"
wda wait "name == 'copyRecent'" 60; sleep 1; shot recent-text
if wda wait "name == 'retryRecording'" 1 2>/dev/null; then fail "the recording is still there"; fi
notes
