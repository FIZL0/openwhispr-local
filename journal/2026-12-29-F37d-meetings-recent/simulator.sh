#!/usr/bin/env bash
# Pictures of Meetings and Recent in each state in the Simulator:  simulator.sh PHONE OUT LOOK SIZE [SHOT...]
# PHONE is a booted device of x86sim with the test build on it. A shot is STATE or STATE:N, the Nth meeting opened.
# SCREENS=3 also takes what comes further down.
set -u
phone=$1 out=$2 look=$3 size=$4; shift 4
export X86SIM_MAX_LOAD=8x
q() { timeout 100 "$HOME/.local/share/simbox/home/engine/x86sim/current/x86sim.AppImage" --phone "$phone" "$@"; }
tap() { for _ in 1 2 3 4 5 6; do q tap "$1" --after none >/dev/null 2>&1 && return; q scroll down 0.6 --after none >/dev/null; sleep 1; done; echo "no $1"; }
mkdir -p "$out"; q ui appearance "$look" >/dev/null; q ui content_size "$size" >/dev/null; sleep 2
[ $# -gt 0 ] || set -- empty problem recording paused list list:1 list:2 list:3 list:4 list:5 list:6 list:7 list:8 \
  recent-empty recent-dictations recent-recordings recent-working
for shot in "$@"; do
  state=${shot%%:*}; row=openMeetings option=-testMeetings value=$state
  case $state in recent-*) row=openRecent option=-testRecent value=${state#recent-} ;; esac
  q launch --terminate-running-process com.ryha.openwhisprlocal -testHome ready "$option" "$value" >/dev/null
  q wait-for "heading:OpenWhispr Local" --timeout 20 >/dev/null; sleep 1
  tap "id:$row"; sleep 2
  case $shot in *:*) tap "id:meeting ${shot#*:}"; sleep 2 ;; esac
  name=$look-$size-${shot/:/-}
  for ((n = 0; n < ${SCREENS:-1}; n++)); do
    [ $n = 0 ] || { q scroll down 0.8 --after none >/dev/null; sleep 1.5; }
    q screenshot "$out/$name-$n.png" >/dev/null 2>&1 || echo "no $name-$n"
  done
done
q ui appearance light >/dev/null; q ui content_size large >/dev/null
