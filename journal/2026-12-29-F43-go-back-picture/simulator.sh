#!/usr/bin/env bash
# Pictures of the go-back screen in the Simulator:
#   simulator.sh PHONE OUT LOOK SIZE [MOMENT...]
# PHONE is a booted device of x86sim with the test build on it. LOOK: light | dark. SIZE: large | accessibility-extra-extra-extra-large …
# MOMENT: seconds in the loop (default 0.6 1.3 1.9 3), or `loop` for the animation as it runs. TRIP=text-ready takes the other screen.
set -u
export X86SIM_MAX_LOAD=8x
phone=$1 out=$2 look=$3 size=$4; shift 4
app=com.ryha.openwhisprlocal trip=${TRIP:-swipe-back}
q() { timeout 100 "$HOME/.local/share/simbox/home/engine/x86sim/current/x86sim.AppImage" --phone "$phone" "$@"; }
mkdir -p "$out"
q ui appearance "$look" >/dev/null
q ui content_size "$size" >/dev/null
sleep 2
[ $# -gt 0 ] || set -- 0.6 1.3 1.9 3
for moment in "$@"; do
  still=(-testTripMoment "$moment"); [ "$moment" != loop ] || still=()
  q launch --terminate-running-process $app -testHome ready -testTrip "$trip" "${still[@]}" >/dev/null 2>&1
  q wait-for "heading:${TITLE:-The microphone is on}" --timeout 40 >/dev/null 2>&1
  q wait still 5 >/dev/null 2>&1
  sleep 2
  q screenshot "$out/$trip-$look-$size-$moment.png" >/dev/null 2>&1 || echo "no picture: $trip-$look-$size-$moment"
done
