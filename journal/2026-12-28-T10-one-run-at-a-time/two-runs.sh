#!/usr/bin/env bash
# Two runs of tools/device-test.sh from one worktree, with a fake rig, `ios` and python3: no phone is touched.
# The lock itself is iFizBox's own ui-15.sh, on a lock folder of its own. Needs a build in ios/build (--no-build).
#   two-runs.sh WORKDIR     WORKDIR: a new folder for the fakes and the logs
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
real=${OWL_IFIZBOX:-$HOME/repos/iFizBox}/tools/ui-15.sh
mkdir "$1"; w=$(cd "$1" && pwd)
mkdir "$w/tools" "$w/bin" "$w/run"
cat >"$w/tools/ui-15.sh" <<F
export XDG_RUNTIME_DIR=$w/run IFIZBOX_UI_TIDY=0
owner=$w/run/ifizbox-15-ui.lock/owner
case \$1 in lock|unlock) exec sh "$real" "\$@" ;; esac
[ "\$(cat "\$owner")" = "\$1" ] || { echo "not the holder: \$*" >>"$w/calls"; exit 1; }
echo "\$(date +%s) \$*" >>"$w/calls"
case \$2 in
  up) sleep "\${FAKE_UP:-0}"; exit "\${FAKE_UP_EXIT:-0}" ;;
  install) [ -z "\${FAKE_STEAL:-}" ] || echo thief >"\$owner" ;;
esac
F
for name in ios python3; do
  printf '#!/bin/sh\necho "%s $*" >>"%s/calls"\n' $name "$w" >"$w/bin/$name"
  chmod +x "$w/bin/$name"
done
export PATH=$w/bin:$PATH OWL_IFIZBOX=$w IFIZBOX_15_RIG=$w IFIZBOX_15_UDID=fake
bad() { echo "two-runs: FAILED: $*" >&2; exit 1; }

echo "== the second run waits for the first"
FAKE_UP=8 FAKE_UP_EXIT=1 "$root/tools/device-test.sh" --no-build --out "$w/first" >"$w/first.log" 2>&1 & first=$!
sleep 3
FAKE_UP_EXIT=1 "$root/tools/device-test.sh" --no-build --out "$w/second" >"$w/second.log" 2>&1 & second=$!
sleep 3
grep "waiting: .*locked by owl-.*-$first " "$w/second.log" || bad "the second run did not wait"
if grep -- "-$second " "$w/calls"; then bad "the second run used the device beside the first"; fi
wait $first || true
timeout 60 tail --pid=$second -f /dev/null
grep -- "-$second up" "$w/calls" || bad "the second run never got its turn"
[ ! -e "$w/run/ifizbox-15-ui.lock" ] || bad "the lock was not given back"

echo "== a run that lost the lock touches nothing"
: >"$w/calls"
if FAKE_STEAL=1 "$root/tools/device-test.sh" --no-build --out "$w/lost" >"$w/lost.log" 2>&1; then bad "it passed"; fi
grep "lost the device's lock" "$w/lost.log" || bad "it did not say so"
sed -n '/ install /,$p' "$w/calls" | tail -n +2 >"$w/after"
[ ! -s "$w/after" ] || bad "it went on: $(cat "$w/after")"
[ "$(cat "$w/run/ifizbox-15-ui.lock/owner")" = thief ] || bad "it freed the other run's lock"
echo "two-runs: passed"
