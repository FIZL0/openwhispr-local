#!/usr/bin/env bash
# Pictures of every state of the home screen in the Simulator:  sim.sh PHONE OUT KIND LOOKS SIZES   KIND: after | before
set -u
x="$HOME/.local/share/simbox/home/engine/x86sim/current/x86sim.AppImage"
phone=$1 out=$2 kind=$3 looks=$4 sizes=$5; app=com.ryha.openwhisprlocal; mkdir -p "$out"
q() { timeout 120 "$x" --phone "$phone" "$@"; }
go() { name=$1; shift; q launch --terminate-running-process $app "$@" >/dev/null 2>&1; sleep ${WAIT:-4}; q screenshot "$out/$name.png" >/dev/null 2>&1 || echo "no $name"; }
if [ $kind = after ]; then states="nothing downloading ready failed microphone-on recording writing meeting meeting-paused"; else states="nothing downloading ready recording meeting"; fi
[ -z "${STATES:-}" ] || states=$STATES
for size in $sizes; do for look in $looks; do
  q ui appearance $look >/dev/null; q ui content_size $size >/dev/null; sleep 2
  for s in $states; do go "$kind-$look-$size-$s" -testHome $s; done
done; done
if [ $kind = before ]; then for s in idle recording; do go "hex-$s" -hexHome $s; done; fi
q ui appearance light >/dev/null; q ui content_size large >/dev/null
