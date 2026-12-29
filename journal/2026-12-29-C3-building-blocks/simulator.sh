#!/usr/bin/env bash
# One screen for each shared building block, to compare before and after:  simulator.sh PHONE OUT
# PHONE is a booted device of x86sim with the test build on it.
set -u
phone=$1 out=$2 app=com.ryha.openwhisprlocal
export X86SIM_MAX_LOAD=8x
q() { timeout 120 "$HOME/.local/share/simbox/home/engine/x86sim/current/x86sim.AppImage" --phone "$phone" "$@"; }
tap() { for _ in 1 2 3 4 5 6 7 8; do q tap "$1" --after none >/dev/null 2>&1 && return; q scroll down 0.6 --after none >/dev/null; sleep 1; done; echo "no $1"; }
start() { q launch --terminate-running-process $app "$@" >/dev/null 2>&1; sleep "${WAIT:-6}"; }
shot() { q screenshot "$out/$1.png" >/dev/null 2>&1 || echo "no $1"; }
mkdir -p "$out"; q ui appearance light >/dev/null; q ui content_size large >/dev/null; sleep 2
for s in welcome landed; do start -testSetup $s; shot setup-$s; done
for s in empty list recording; do start -testHome ready -testMeetings $s; tap id:openMeetings; sleep 3; shot meetings-$s; done
for n in 1 2 3 4; do start -testHome ready -testMeetings list; tap id:openMeetings; sleep 2; tap "id:meeting $n"; sleep 3; shot meeting-$n; done
for s in dictations recordings; do start -testHome ready -testRecent $s; tap id:openRecent; sleep 3; shot recent-$s; done
for page in Models "Word list" About; do
  start -testHome ready; tap id:openSettings; sleep 2; tap "button:$page"; sleep 3; shot "settings-${page// /-}"
done
