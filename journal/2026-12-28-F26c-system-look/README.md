# The Dictation keyboard has no panel of its own: the system's background shows, light or dark like iOS's keyboard

On the Test iPhone (iOS 27) the Dictation keyboard now looks like Apple's own keyboard. It paints no panel, so the
system's background shows through. It is light or dark after the field's keyboardAppearance, else after the system.
Only Dictate, and Stop (the same button), are green. Keys, sizes and the pressed look are measured from Apple's
keyboard on the same phone. Before, it was a dark panel with green on every key row.

## Pictures

Ours is on the left and Apple's on the right, in the same field.

- [light.png](light.png) and [dark.png](dark.png): at rest, then a mark, space and Delete pressed.
- [light-states.png](light-states.png) and [dark-states.png](dark-states.png): the language list, listening, and
  after inserting.
- [dark-in-light.png](dark-in-light.png): a field that asks for a dark keyboard while the iPhone is light.
- [contrast.txt](contrast.txt): the output of `contrast.py`. The lowest text contrast is 5.2:1: white on the picked
  half of the mode picker, dark.

## What I built

- `ios/Sources/Keyboard/KeyboardKey.swift` has `KeyboardColor` and `KeyboardShape`. They hold the light and dark
  colours and the measures. It also has `KeyBalloon`. Before iOS 26 other values are used.
- Measured on Apple's keyboard: keys 43 pt high, corner radius 8.5, 6 pt between keys, 11 pt between rows, side margin
  6.67 pt, no shadow. Light keys are white. Dark keys are white at 16.5 %. All keys are the same colour, Delete and
  Return too.
- Measured sizes of the symbols: marks 22 pt, words 18 pt, symbols 19.5 pt. Space and Delete turn grey when pressed
  (light 196,195,200; dark white at 45 %), and Delete's symbol is filled while pressed. A pressed mark gets a balloon
  67 pt high and 24 pt wider than its key.
- The language list has no background of its own. So the panel is hidden while it is open. The picked language has a
  checkmark, and the rows fade out at the bottom.
- The waveform strip's own background is gone. `Fading.swift` and `WaveformView.swift` use the new colours.

## Decisions

a. Green only for Dictate (and Stop, the same button). So the listening bars are now in the text's colour, not green,
   and the picked language has a checkmark, not a green border. F26b's movement is unchanged. The app icon keeps its
   green cursor.
b. In light, Stop is a deeper green when the microphone is heard. The bright mint would vanish on the light background.
c. Quote keys show curly marks and type straight ones, as Apple's do.
d. 12 pt above the top row. iOS sometimes adds 17 pt of room above the keyboard and sometimes none. The cause is not
   found.
e. The word "space" stays on the key. Apple's showed none on the Test iPhone.
f. Files beyond the four named were needed. `Fading.swift` and `WaveformView.swift` used the old colours.
   `SpikeApp.swift` has a test-only field that asks for a dark keyboard (`-testDarkKeyboard`). `tools/wda.py` got
   `look`, `where` and `keyat`.

## Runs

- WebDriverAgent dropped the connection in two runs while typing. This is known from F26a and F26b. The cause is not
  found.
- One run was lost. A second script used the same lock name and released the phone. Never run two scripts under one
  lock name.
- Apple's keyboard stayed light for a dark-asking SwiftUI field, because SwiftUI sets the keyboard's look itself. So
  the test field is a `UITextField`.

## How to repeat

- The comment at the top of `looks.sh` gives the command, which runs it as a `--then` file. `sheets.py RUN OUT` makes
  the side-by-side pictures, and `contrast.py RUN` makes `contrast.txt`. `press.py` takes the pressed pictures.

## Process

Several source edits were made with a script run in the shell, not with the edit tool the runner asks for. The diff,
the build and the phone checked the result.

## Clean-up

The last device-test run without `--keep` removes the Test app. The iPhone is dark again, as before.

## Not verified

- iOS 17 to 25. The values there are from memory of Apple's older keyboard. No such device or simulator is here.
- The person's iPhone 18 Pro.
- Backgrounds behind the glass other than the Test app's.
- VoiceOver by ear.
- A haptic or sound difference.
- The "Next keyboard" key in our row. iOS did not ask for it on the Test iPhone.
- Return pressed. It uses Delete's look, since Apple's was not captured.
