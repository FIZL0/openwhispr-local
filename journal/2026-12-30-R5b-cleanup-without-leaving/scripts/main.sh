# The unchanged main build: does "Open the app" put the text in the field? Three trips with the app not running.
. /home/ryha/.cache/claude-tmp/claude-1000/s/824383403579/scratchpad/spike/common.sh
open_app -testKeyboardInput ribbon-sample.wav -testKeyboardCleanup missing; sleep 2; wda stop "$app"; sleep 7
for run in 1 2 3; do
  clean_note; no_app
  take_watch "main-$run" 10
  sleep 5; say "main $run, note after 5 more seconds: $(note_text | head -c 200)"
  app_log; grep -h 'heard by the keyboard\|return:' "$out/app-log.txt" | tail -2
  sleep 6
done
