# F36b: swipe typing in the full keyboard, in English

With the setting Full keyboard on, a finger that slides over the letters of a word types it, and other readings are among
the suggestions. Checked on the Test iPhone (iPhone 15 Pro) in Notes: "hello", "keyboard" and "world" were swiped and all
three came out right. Tapping, autocorrect and dictating still work.

## What changed

- `FullKeyboardView+Swipe.swift` gives the keys Hex's `SwipeTyping` each time the keyboard appears, and takes it away with
  VoiceOver on, as Hex's `syncSwipeTyping` does.
- `en.hxkg` (608 bytes) is bundled in `FullKeyboard.framework`. `NOTICE` credits FUTO and How-We-Swipe.
- `tools/wda.py path` slides one finger through points, so that a device test can swipe a word.
- The spec, the READMEs, the device testing page and the glossary say so.

## Decisions

- No switch of its own: it is on with the full keyboard, as in Hex.

## Memory

The keyboard's limit is 177 MB. Read from the keyboard's own log after each transcription (`memory.txt`), Ribbon 1 loaded:

- Before the swipes: 102 and 100 MB.
- After three swipes and some taps: 100 and 100 MB.

The swipe reader is already there in the "before" numbers. F36 measured 102 to 103 MB in Notes without it.

## Checked

- `iphone.sh` is the check, with `tools/device-test.sh --then`. `states.png`: after "Hello", after "world", after the
  last dictation.
- `tools/check.sh` passed. The standard `tools/device-test.sh` passed too, and took the app off the iPhone again.

## Tried and failed

- The first run stopped at "no key Dictate". The language and mode were still open after Raw was picked, and they cover
  Dictate. The check now types a space first, which closes them.

## Not verified

- A person's own swipes: the test slides in straight lines from key to key, at an even speed.
- VoiceOver on: that swiping is off then was read in the code, not tried.
- Landscape, other iPhone sizes and the light appearance.
