#!/usr/bin/env bash
# Does the Dictation keyboard open on an older iOS, where Apple's FoundationModels is missing or older?
#   older-ios-sim.sh DEVICE IPA OUT GLOBE_X GLOBE_Y    (the globe's middle, in points)
# DEVICE is a booted Simulator device with nothing of ours on it. Hold iFizBox's Simulator lock meanwhile. It installs
# the app, turns the keyboard on with Full Access in Settings, and opens it in the test page's field.
set -u
sim=("$HOME/.local/share/simbox/home/engine/x86sim/current/x86sim.AppImage" --phone "$1")
ipa=$2 out=$3
app=com.ryha.openwhisprlocal
mkdir -p "$out"
s() { timeout 120 "${sim[@]}" "$@" >"$out/last.txt" 2>&1 || { echo "failed: $*"; tail -n 2 "$out/last.txt"; }; sleep 3; }
either() { "${sim[@]}" tap "$1" --after none >/dev/null 2>&1 || s tap "$2" --after none; sleep 3; }  # iOS 26's name, else iOS 18's
field() { s launch $app -testPage; sleep 5; s tap id:tryField --after none; }

s install "$ipa"
s keyboard hardware disconnect
s launch $app -testPage -testReset; sleep 5
field  # iOS's tip about swiping comes with the first keyboard
"${sim[@]}" tap button:Continue --after none >/dev/null 2>&1

s launch com.apple.Preferences
s tap id:com.apple.settings.general --after none
s scroll-to Keyboard
s tap Keyboard --after none
either id:KEYBOARDS button:Keyboards
either id:AddNewKeyboard 'Add New Keyboard'
s tap id:$app --after none
s tap id:$app.keyboard --after none
s set-value 'switch:Allow Full Access' 1
s tap button:Allow --after none
"${sim[@]}" snapshot | grep 'Full Access'

field
for try in 1 2 3; do  # the first pick can fall back to Apple's while the keyboard's process is starting (T19)
  s long-press "$4" "$5" --ms 1200 --after none
  s tap 'OpenWhispr Local, English' --after none; sleep 9
  [ -z "$("${sim[@]}" ps OpenWhisprLocalKeyboard | grep openwhisprlocal.keyboard)" ] || break
done
"${sim[@]}" ps OpenWhisprLocalKeyboard
"${sim[@]}" screenshot "$out/keyboard.png"
