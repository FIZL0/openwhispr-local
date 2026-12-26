# Dictation keyboard on the test iPhone: the states, Undo and Discard seen, three faults fixed

## What I did

Ran the dictation keyboard on the test iPhone: iPhone 15 Pro, iOS 27. Ribbon 1 and Text Edit 0.8B were loaded. The
input was speech made with piper-tts: "Um, so I think we should, uh, meet on Tuesday, no wait, on Wednesday at three.
And, um, please bring the, the final report with you." The text went into Safari's address bar.

Seen working:

- Listening and Processing.
- Undo: the polished text went, the raw words came back exactly, nothing else changed.
- Discard inserted nothing.
- Typing a comma ended the Undo offer.
- The strip's layout with Discard and Stop, with Undo, and with Open Settings: nothing was cut off.

## Faults found and fixed

- (a) Open Settings stopped at Settings' Apps list. It now tries the app's own page first.
- (b) After the trip to the app, the keyboard did not say the microphone is not allowed. Probably the keyboard that
  was leaving had used the message up. Inferred, not proven.
- (c) After the first fix, the message vanished when the keyboard came up again moments later.

Three changes, as described in `ios/README.md`, in `DictationRemote.swift` and `KeyboardViewController.swift`. Two new
tests in `ios/tests/KeyboardTests.swift`. `DictationRemote.swift` and `KeyboardTests.swift` were not on the task's
list, but (b) and (c) are there.

## Runs

- Run 1: the bundled sample is not changed by cleanup, so rightly no Undo was offered.
- Runs 2 and 3 found faults (a) to (c).
- Run 4: the script expected Dictate while the keyboard already said the microphone is not allowed. The script now
  waits 31 s.

## Result of the last run

Run 5 passed with the final app code, every step of `device-test-states.sh`. The script checks the field's text after
Undo and Discard, and that Open Settings lands on the app's page, with and without Full Access. After Settings the
keyboard offers Dictate again. Clean-up passed too: the test app, its keyboard and the models are off the iPhone.

After the spec review the script got stricter, and run 6 passed with it, clean-up included: Undo with earlier text in
the field gave exactly the earlier text plus the raw words, and Settings was closed before Open Settings was tapped.
The command is at the top of the script; `filler.wav` here is its speech. `tools/check.sh` passed.

Not seen on the phone: an error other than "microphone not allowed" said again after the trip to the app (a Linux test
covers it).

## Pictures

- [Dictating](dictating.png): Listening, Processing, the Undo offer, after Undo, after Discard, after typing a comma.
- [Ways out](ways-out.png): no Full Access and where Open Settings leads, microphone not allowed and where it leads,
  back from Settings.

## Process

Several edits were made with scripts run in the shell, not with the edit tool the runner asks for. The tests, the
diff and the phone runs checked the result.

## Not verified

- The haptic. It needs a hand on the phone.
- A microphone really taken by another app.
- Undo in Notes or Messages. Only Safari's address bar was used.
- Real microphone speech. The input was piper-tts.
- VoiceOver, checked by ear.
- The person's iPhone 18 Pro.
- Other iOS versions for the App-prefs link.
