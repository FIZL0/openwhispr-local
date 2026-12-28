#!/usr/bin/env bash
# A field that asks for a dark keyboard while the iPhone is light, ours and Apple's:  dark-in-light.sh OUT
sim=("$HOME/.local/share/simbox/home/engine/x86sim/current/x86sim.AppImage" --phone owl-ios18)
s() { "${sim[@]}" "$@" >/dev/null 2>&1; }
pick() { s long-press 42 812 --ms 900 --after none; sleep 2; s tap "$1" --after none || echo "no row $1" >&2; sleep 4; }
s ui appearance light
s terminate com.ryha.openwhisprlocal; s launch com.ryha.openwhisprlocal -testDarkKeyboard; sleep 7
s tap id:darkField --after none; sleep 5
pick 'OpenWhispr Local, English'; s screenshot "$1/ours-dark-in-light.png"
s long-press 91 752 --ms 2500 --after none & sleep 0.35; s screenshot "$1/ours-dark-in-light-question.png"; wait
pick 'English (US)'; s screenshot "$1/apple-dark-in-light.png"
