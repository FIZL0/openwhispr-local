#!/usr/bin/env bash
# Pictures of every step of the setup in the Simulator:  simulator.sh PHONE OUT "LOOKS" "SIZES"
# PHONE is a booted device of x86sim with the test build on it. STATES picks some of the steps.
set -u
x="$HOME/.local/share/simbox/home/engine/x86sim/current/x86sim.AppImage"
phone=$1 out=$2 looks=$3 sizes=$4; app=com.ryha.openwhisprlocal; mkdir -p "$out"
q() { timeout 120 "$x" --phone "$phone" "$@"; }
for size in $sizes; do for look in $looks; do
  q ui appearance "$look" >/dev/null; q ui content_size "$size" >/dev/null; sleep 2
  for s in ${STATES:-welcome microphone microphone-off keyboard keyboard-on waiting stopped try-it unpolished landed}; do
    q launch --terminate-running-process $app -testSetup "$s" >/dev/null 2>&1; sleep "${WAIT:-5}"
    q screenshot "$out/$look-$size-$s.png" >/dev/null 2>&1 || echo "no $s"
  done
done; done
q ui appearance light >/dev/null; q ui content_size large >/dev/null
