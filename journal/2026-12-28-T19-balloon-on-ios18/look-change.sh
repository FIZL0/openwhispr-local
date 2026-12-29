#!/usr/bin/env bash
# The balloon over a held "?" in a field that asks for a dark keyboard, before and after the iPhone's look changes while
# the Dictation keyboard stays open:  look-change.sh OUT
# The device owl-ios18 is booted, with the app, its keyboard and Full Access. Prints the keyboard's process ID each
# time: it must stay the same across a change.
set -u
sim=("$HOME/.local/share/simbox/home/engine/x86sim/current/x86sim.AppImage" --phone owl-ios18)
out=$1
app=com.ryha.openwhisprlocal
s() { "${sim[@]}" "$@" >/dev/null 2>&1; }
pid() { "${sim[@]}" ps OpenWhisprLocalKeyboard | awk '/openwhisprlocal.keyboard/ {print $1}'; }
press() { # NAME X Y: a picture while the finger is down
  "${sim[@]}" long-press "$2" "$3" --ms 2500 --after none >/dev/null 2>&1 & local p=$!
  sleep 0.6; s screenshot "$out/$1.png"; wait $p; sleep 1
  echo "$1: keyboard process $(pid)"
}
pick() { s long-press 42 812 --ms 900 --after none; sleep 2; s tap "$1" --after none || echo "no row $1" >&2; sleep 12; }
for start in dark light; do
  [ $start = dark ] && then=light || then=dark
  s ui appearance $start; sleep 3
  s terminate $app; sleep 1
  old=$(pid); [ -n "$old" ] && s spawn /bin/kill -9 "$old"
  s launch $app -testPage -testDarkKeyboard; sleep 8
  s tap id:darkField --after none; sleep 4
  pick 'OpenWhispr Local, English'
  press "ours-started-$start" 91 752
  s ui appearance $then; sleep 4
  press "ours-started-$start-then-$then" 91 752
done
