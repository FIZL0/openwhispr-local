#!/usr/bin/env bash
# Pictures of the Dictation keyboard and of Apple's in the iOS 17.5 simulator, at rest and pressed: T14's looks.sh and
# dark-in-light.sh, for an x86sim of its own and today's test page.
#   X86SIM=x86sim.AppImage PHONE=owl-ios17 looks.sh OUT [light|dark|dark-in-light]...
# The device is booted, with a test build of the app (ios/build.sh --device), its keyboard and Full Access.
# Points of the keys on an iPhone 15 Pro (393 x 852); taps take pixels, long presses points.
set -u
sim=("$X86SIM" --phone "$PHONE")
out=$1; shift
s() { timeout 60 "${sim[@]}" "$@" >/dev/null 2>&1; }
shot() { timeout 60 "${sim[@]}" screenshot "$out/$1.png" >/dev/null && echo "$out/$1.png"; }
press() { # NAME X Y: a picture while the finger is down
  s long-press "$2" "$3" --ms 2500 --after none & local p=$!
  sleep "${HOLD:-0.35}"; shot "$1"; wait $p; sleep 1
}
pick() { # NAME: hold the globe, then its row
  s long-press 42 812 --ms 900 --after none; sleep 2
  s tap "$1" --after none || echo "no row $1" >&2
  sleep 4
}
field() { # ID [launch option]
  s terminate com.ryha.openwhisprlocal; s launch com.ryha.openwhisprlocal -testPage ${2:-}; sleep 7
  s tap "id:$1" --after none || echo "no field $1" >&2
  sleep 5
}
for look in "$@"; do
  id=tryField option=
  if [ "$look" = dark-in-light ]; then id=darkField option=-testDarkKeyboard; s ui appearance light; else s ui appearance "$look"; fi
  sleep 2
  field $id $option; pick 'OpenWhispr Local, English'
  shot ours-$look
  press ours-$look-question 91 752
  press ours-$look-space 257 752
  press ours-$look-delete 321 752
  s tap 300 1944; sleep 2; shot ours-$look-languages
  s tap 60 1944; sleep 1.5
  field $id $option; pick 'English (US)'
  shot apple-$look-letters
  press apple-$look-space 196 753
  press apple-$look-delete 368 699
  s tap 72 2259; sleep 2; shot apple-$look
  press apple-$look-question 197 699
done
