#!/usr/bin/env bash
# B4's Safari check on an iPhone 18 Pro in the Simulator:  safari-sim.sh DEVICE OUT
# The device is booted, has our keyboard (Full Access off), and Safari's address bar is open with it. Hold iFizBox's
# Simulator lock meanwhile. Then: python3 contrast-sim.py OUT SHEET.jpg
set -u
sim=("$HOME/.local/share/simbox/home/engine/x86sim/current/x86sim.AppImage" --phone "$1")
out=$2; mkdir -p "$out"
s() { timeout 90 "${sim[@]}" "$@" >/dev/null 2>&1 || echo "failed: $*"; }
took() { sleep 3; s screenshot "$out/$1.png"; echo "$1"; }
address() { s launch com.apple.mobilesafari; sleep 3; s tap Address --after none; sleep 3; }
reopened() { s tap id:CancelBarItemButton --after none; sleep 2; s tap Address --after none; sleep 3; }
s ui appearance dark; took 1-dark-while-open
s ui appearance light; took 2-light-while-open
reopened; took 3-light-reopened-in-safari
s ui appearance dark; took 4-dark-while-open
reopened; took 5-dark-reopened-in-safari
s home; sleep 2; s ui appearance light; sleep 2; address; took 6-light-from-background
s home; sleep 2; s ui appearance dark; sleep 2; address; took 7-dark-from-background
