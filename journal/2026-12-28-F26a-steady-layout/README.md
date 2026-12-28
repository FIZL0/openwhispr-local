# Dictation keyboard layout is steady on the test iPhone: nothing moves or changes size

On the Test iPhone (iPhone 15 Pro, iOS 27) nothing in the Dictation keyboard moves or changes size from Ready through
start, stop, Undo and Discard. Words, colours and buttons fade in place in 0.2 s.

## Pictures

Before is on the left and after on the right, 15 a second.

- [Dictate](dictate.png), [Stop](stop.png), [Undo](undo.png), [Discard](discard.png).
- [Three fast taps](fast1.png).
- After only: [Reduce Motion](reduce-motion.png). With Reduce Motion on, the X fades and does not grow when a
  dictation starts.
- After only: [Open Settings](open-settings.png). With no Full Access, the longest button words and a three-line
  message fit.

## What I built

- `ios/Sources/Keyboard/Fading.swift` is new. It holds `Fade`, `FadingStack` and `FadingButton`. `KeyboardViewController`
  uses them.
- `DictationStateMachine` gets `spoken`, which holds the words for VoiceOver ("Starting…", "Listening…"), and
  `canPick`. It lost the Cancel button.
- Two new tests in `KeyboardStateTests`. All 13 pass. `tools/check.sh` passed.

## Decisions

1. Stop shows from the tap, also while the dictation is starting, where Cancel was. Otherwise the button would change
   twice. The tap does what Cancel did: it takes the request back before the app records.
2. Stop starts in Dictate's green (it was grey) and brightens when sound comes in. Its colour changes a second time on
   purpose. That is what tells the person the microphone is on.
3. The large button is 124 pt and the side button is 52 pt. Button words are 15 pt and messages 13 pt, up to three
   lines (they were larger, at two lines). The room for messages is narrower now, so the text is smaller.
4. "Processing…" stays as words. F26b replaces it with a pattern.

## Found by the check

The Raw/Polished picker ignored being made one accessibility element. Its two halves still read as usable. A view
around the picker now speaks for it: "Mode, Polished", dimmed. Language is dimmed too. Stop has the value "Listening…".
This was read in the phone's accessibility tree.

## Runs

- The first "before" run did not find the Dictate button. The screenshot colours differ from the colours in the code.
- A second run started while the first was still cleaning up under the same lock. It lost the lock.
- One run died when WebDriverAgent dropped the connection while typing with the keyboard. It was not seen again in the
  later runs. The cause is not found.
- One run was cut off by my own 10-minute limit while the models downloaded again.
- The Settings link `App-prefs:ACCESSIBILITY` stops at the Apps list on iOS 27. So `more.sh` goes through the first
  screen of Settings.

## How to repeat

- `series.sh` and `more.sh` are `--then` files for `tools/device-test.sh`. `more.sh` runs `series.sh` first.
- `record.py` records WebDriverAgent's picture stream on port 9100.
- `compare.py` makes the before and after pictures.

## Process

The first round of source edits was made with a Python script run in the shell, not with the edit tool the runner
asks for. The diff, the tests and the phone checked the result.

The spec review found nothing to fix. Its notes are decisions 1 to 3 above and the bars, which are F26b's.

## Clean-up

Reduce Motion is off on the phone again. A last `tools/device-test.sh` run without `--keep` removes the test app, its
keyboard and the models from the Test iPhone.

## Left for F26b

- The bars still turn into dots, and dim to bright, in one frame.

## Not verified

- VoiceOver by ear. Only the accessibility tree was read, so what VoiceOver announces, and when, is not checked.
- Narrower iPhones (375 pt).
- The person's iPhone 18 Pro.
- Microphone-busy Retry on the phone. It uses the same button code, and its state is covered by a Linux test.
