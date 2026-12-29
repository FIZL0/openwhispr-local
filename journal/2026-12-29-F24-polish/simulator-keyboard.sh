#!/usr/bin/env bash
# The dictation keyboard on a Simulator that has the test build:
#   simulator-keyboard.sh PHONE add                       turns it on in Settings, with Full Access
#   simulator-keyboard.sh PHONE OUT LOOK SIZE             pictures: at rest, mode, language, more languages
# PHONE is f24se (iPhone SE, 375 x 667) or f24pro (iPhone 18 Pro, 402 x 874): the taps go by position, as the Simulator
# does not always find the keyboard's own buttons. A dictation can't be shown here: there are no models.
set -u
export X86SIM_MAX_LOAD=8x
phone=$1; shift
app=com.ryha.openwhisprlocal
q() { timeout 100 "$HOME/.local/share/simbox/home/engine/x86sim/current/x86sim.AppImage" --phone "$phone" "$@"; }
tap() { for _ in 1 2 3 4 5 6; do q tap "$1" --after none >/dev/null 2>&1 && { sleep 2; return; }; q scroll down 0.5 --after none >/dev/null 2>&1; sleep 1; done; echo "no $1"; }
if [ "$1" = add ]; then
  q launch --terminate-running-process com.apple.Preferences >/dev/null; sleep 4
  tap button:General; tap button:Keyboard; tap button:Keyboards; tap id:AddNewKeyboard; tap "OpenWhispr Local"
  tap "OpenWhispr Local"; tap "switch:Allow Full Access"; tap button:Allow
  q snapshot
  exit
fi
out=$1 look=$2 size=$3
case $phone in
  f24se) globe="74 644" row=105,520 mode=328,545 language=220,545 more=270,545 close=352,545 ;;
  *) globe="42 822" row=105,690 mode=349,676 language=245,676 more=290,676 close=378,676 ;;
esac
mkdir -p "$out"; q ui appearance "$look" >/dev/null; q ui content_size "$size" >/dev/null; sleep 2
q launch --terminate-running-process $app -testPage YES >/dev/null; sleep 7
tap id:tryField; sleep 3
shot() { sleep 1.5; q screenshot "$out/$look-$size-keyboard-$1.png" >/dev/null 2>&1; }
at() { q tap "$1" --after none >/dev/null 2>&1; }
if q snapshot | grep -q 'key "Q"'; then
  q long-press $globe --ms 1200 --after none >/dev/null 2>&1; shot menu; at "$row"; sleep 5
fi
shot rest
at "$mode"; shot mode; at "$close"; sleep 1
at "$language"; shot language; at "$more"; shot more; at "$close"
