# F36d: key clicks in the full keyboard

Every key of the full keyboard now asks iOS for its key click, beside the haptic tick it already had. Checked on the
Test iPhone (iPhone 15 Pro) in Notes: both keyboards lay out and type, and the device log shows the 13 taps on the full
keyboard asking iOS for the click sound, and none for the taps on the dictate bar's keys. Whether the click is heard
was not checked: the Test iPhone is in silent mode.

## What changed

- `FullKeyboardView.swift`: `keyFeedback()` calls `UIDevice.current.playInputClick()` before the tick, so every key
  of the full keyboard asks for a click, suggestions and delete repeats too.
- `ios/Sources/Keyboard/KeyboardInputView.swift` is new. It is the keyboard's root view and adopts
  `UIInputViewAudioFeedback`, which UIKit needs before it plays a click. It is after Hex's file of the same name, and
  keeps its licence line.
- `KeyboardViewController.swift`: `loadView` puts that root view in place of the one iOS made, with the same frame and
  sizing. The dictate bar sits in the same root view; it never asks for a click, so it stays silent.

## Decisions

- No setting of ours. iOS decides whether the click is heard: Sounds & Haptics > Keyboard Feedback > Sound, and
  silent mode.

## Checked

- `iphone.sh` through `tools/device-test.sh --then` on the Test iPhone, in Notes. `states.png`: the dictate bar, and
  the full keyboard after typing "Hello there".
- The device log: 13 taps on the full keyboard made 13 requests for system sound 1104 (`key_press_click.caf`,
  category KeyPressed). Three taps on the dictate bar's keys made none.
- `sound-off.sh`, the same way: with iOS's Keyboard Feedback > Sound on, 7 keys asked for 7 clicks; with it off, for
  none. The switch was on before, and is on again.
- The standard `tools/device-test.sh` passed too, and took the app off the iPhone again.
- `tools/check.sh` passed.

## Tried and failed

- The first run of `sound-off.sh` found no Keyboard Feedback row: the link `App-prefs:Sounds` opens the list of apps on
  this iOS. The check now opens Settings from the top. Nothing had been changed by then.

## Not verified

- Hearing the click. The Test iPhone is in silent mode, so iOS got the requests and played nothing
  (`mShouldPlayAudio 0`).
- Delete repeats and clicks from suggestions: read in the code only.
- iPad and other sizes.
