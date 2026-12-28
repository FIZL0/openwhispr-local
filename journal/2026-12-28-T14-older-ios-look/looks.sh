#!/usr/bin/env bash
# Pictures of the Dictation keyboard and of Apple's in the iOS 18.5 simulator, light and dark, at rest and pressed.
#   looks.sh OUT [light|dark]...     the device owl-ios18 is booted, with the app, its keyboard and Full Access
# Points of the keys on an iPhone 15 Pro (393 x 852); taps take pixels, long presses points.
set -u
sim=("$HOME/.local/share/simbox/home/engine/x86sim/current/x86sim.AppImage" --phone owl-ios18)
out=$1; shift
s() { "${sim[@]}" "$@" >/dev/null 2>&1; }
shot() { "${sim[@]}" screenshot "$out/$1.png" >/dev/null && echo "$out/$1.png"; }
press() { # NAME X Y: a picture while the finger is down
  "${sim[@]}" long-press "$2" "$3" --ms 2500 --after none >/dev/null 2>&1 & local p=$!
  sleep 0.35; shot "$1"; wait $p; sleep 1
}
pick() { # NAME: hold the globe, then its row
  s long-press 42 812 --ms 900 --after none; sleep 1.5
  s tap "$1" --after none || echo "no row $1" >&2
  sleep 4
}
field() { s terminate com.ryha.openwhisprlocal; s launch com.ryha.openwhisprlocal; sleep 6; s tap id:tryField --after none; sleep 5; }
for look in "$@"; do
  s ui appearance "$look"; sleep 2
  field; pick 'OpenWhispr Local, English'
  shot ours-$look
  press ours-$look-question 91 752
  press ours-$look-space 257 752
  press ours-$look-delete 321 752
  s tap 300 1944; sleep 2; shot ours-$look-languages
  s tap 60 1944; sleep 1.5
  field; pick 'English (US)'
  shot apple-$look-letters
  press apple-$look-space 196 753
  press apple-$look-delete 368 699
  s tap 72 2259; sleep 2; shot apple-$look
  press apple-$look-question 197 699
  press apple-$look-return 344 753
done
