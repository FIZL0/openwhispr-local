#!/usr/bin/env bash
# Pictures of the dictation keyboard on an iPhone SE (Home button, 375 pt) in the Simulator.
#   se.sh OUT     the device owl-se is booted, has our keyboard with Full Access and no Emoji keyboard; Contacts shows a new
#                 contact with our keyboard open. (The app itself crashes in the Simulator, see T14: Dictate cannot be tried.)
# Taps take pixels. Never terminate Contacts: iOS then refuses to link the keyboard's old process.
set -u
sim=("$HOME/.local/share/simbox/home/engine/x86sim/current/x86sim.AppImage" --phone owl-se)
out=$1; mkdir -p "$out"
q() { timeout 90 "${sim[@]}" "$@" >/dev/null 2>&1; }
shot() { q screenshot "$out/$1.png"; echo "$1"; }
for look in light dark; do
  q ui appearance "$look"; sleep 3; shot "$look-rest"
  q tap 660 1090 --after none; sleep 2; shot "$look-mode"
  q tap 715 1090 --after none; sleep 2
  q tap 490 1090 --after none; sleep 2; shot "$look-language"
  q tap 715 1090 --after none; sleep 2
done
q ui appearance light
