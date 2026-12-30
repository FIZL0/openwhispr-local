# Sourced by device-test.sh (--then). SPIKE_TRIES: a file with one JSON config per line. SPIKE_FILES: a folder whose
# files are pushed into the app's Documents (models, set.tsv).
spike_src=${SPIKE_HOME:?}
ribbon_here="label == 'Delete Ribbon 1'"
wda launch "$app" -testPage
wda tap "name == 'setupLater'" 3 2>/dev/null || true
open_app
wda tap "name == 'openSettings'"; sleep 1; wda tap "label BEGINSWITH 'Models'"; sleep 1
if ! wda wait "$ribbon_here" 4 2>/dev/null; then
  say "downloading Ribbon 1"
  wda tap "label == 'Download Ribbon 1'"
  wda wait "$ribbon_here" 1800
fi
wda stop "$app"
for f in ${SPIKE_FILES:-}; do
  say "pushing $f"
  ios15 fsync --app="$app" push --srcPath="$f" --dstPath=/Documents >"$out/push.log" 2>&1 || say "push failed: $(tail -2 "$out/push.log")"
done
if [ -n "${SPIKE_COMPILED:-}" ]; then
  open_app
  for name in $SPIKE_COMPILED; do wait_log "compiled $name" 900; done
fi
if [ -n "${SPIKE_PROBE:-}" ]; then
  open_app -spikeProbe
  wait_log "probe done" 900
fi
while IFS= read -r config <&7; do
  [ -n "$config" ] || continue
  id=$(python3 -I -c 'import json,sys; print(json.loads(sys.argv[1])["id"])' "$config")
  printf '%s' "$config" > "$out/config.json"
  ios15 fsync --app="$app" push --srcPath="$out/config.json" --dstPath=/Documents >/dev/null 2>&1
  ios15 kill --process=OpenWhisprLocalKeyboard >/dev/null 2>&1 || true
  say "try $id"
  open_app
  sleep 2
  wda tap "name == 'tryField'"
  (use_keyboard) || say "use_keyboard failed for $id"
  last=-1 quiet=$SECONDS end=$((SECONDS + ${SPIKE_TRY_LIMIT:-600}))
  while true; do
    app_log
    if grep -qsF "=== end $id ===" "$out/spike-log.txt"; then say "$id finished"; break; fi
    now=$(wc -c < "$out/spike-log.txt" 2>/dev/null || echo 0)
    [ "$now" = "$last" ] || { last=$now; quiet=$SECONDS; }
    if [ $((SECONDS - quiet)) -gt ${SPIKE_QUIET:-90} ]; then say "$id: the keyboard stopped (no log line for ${SPIKE_QUIET:-90} s)"; shot "$id-stopped"; break; fi
    [ $SECONDS -lt $end ] || { say "$id: time limit"; break; }
    sleep 4
  done
done 7< "${SPIKE_TRIES:?}"
return 0
