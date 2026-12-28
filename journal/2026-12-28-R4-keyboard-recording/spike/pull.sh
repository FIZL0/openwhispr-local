#!/bin/sh
# pull.sh OUT [PATTERN SECONDS]: copy the spike's log from the iPhone 15 Pro; with PATTERN, every 15 s until it is there.
# Needs the phone's lock; it touches the lock so that a long wait does not let it go stale.
out=$1 pattern=${2:-} end=$(($(date +%s) + ${3:-0}))
udid=00008130-0018450C3661001C
cd "$HOME/.local/share/ifizbox-rig" || exit 1
while :; do
  touch "${XDG_RUNTIME_DIR:-/tmp}/ifizbox-15-ui.lock/owner"
  timeout 60 ios --udid="$udid" file pull --app-group="${APP_GROUP:-group.com.ryha.sideload.5}" \
    --remote=OpenWhisprLocal/spike.log --local="$out" >/dev/null 2>&1
  [ -z "$pattern" ] && exit 0
  grep -q -- "$pattern" "$out" 2>/dev/null && exit 0
  [ "$(date +%s)" -lt "$end" ] || { echo "no '$pattern' yet"; exit 75; }
  sleep 15
done
