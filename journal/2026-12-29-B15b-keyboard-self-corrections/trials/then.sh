# sourced by device-test.sh
P=/home/ryha/.cache/claude-tmp/claude-1000/s/996457224670/scratchpad
lines=$(wc -l < $P/cleanup-set.tsv)
ios15 fsync --app="$app" push --srcPath=$P/cleanup-set.tsv --dstPath=/Documents >/dev/null 2>&1
ios15 fsync --app="$app" push --srcPath=$P/spike.json --dstPath=/Documents >/dev/null 2>&1
open_app -testCleanupSet
sleep 3
wda tap "name == 'tryField'"; use_keyboard
end=$((SECONDS + 60 + lines * 8))
until app_log; grep -qsx '# done' "$out/cleanup-keyboard.txt"; do
  [ $SECONDS -lt $end ] || fail "no end after $(grep -c . "$out/cleanup-keyboard.txt")"
  sleep 4
done
