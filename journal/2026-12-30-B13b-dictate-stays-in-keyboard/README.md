# B13b: Dictate stays in the keyboard (2026-12-30)

When Ribbon 1 cannot do a take in the dictation keyboard, but Apple's speech files for the language are on the iPhone,
Dictate no longer opens the app. Apple's speech recognition does the take. The fix is a rule (tested on Linux), and the
check FAILED on main's rule before the fix. Which condition it was on the person's iPhone 18 Pro is NOT proven: there is
no log from then.

## What changed
- `ios/Sources/Keyboard/KeyboardDictation.swift`: `RibbonState` says why Ribbon 1 cannot be used now (`RibbonProblem`), and
  `Conditions.appReason` says why the app is opened. A Ribbon 1 problem opens the app only when Apple cannot stand in.
- `ios/Sources/Keyboard/KeyboardTranscriber.swift`: uses Apple's speech recognition whenever Ribbon 1 cannot do the take.
  After two takes in a row with an Apple error or a text that is not sure enough, Apple does not count until the keyboard
  opens again or the language changes (after the review: it was one, so one noisy take could open the app).
- `ios/Sources/Keyboard/KeyboardViewController.swift`: logs each reason the app is opened (`Dictate opens the app: <reason>`)
  in a test build.
- `ios/Sources/Shared/TestInput.swift`: the test-build launch arguments `-testKeyboardProblem NAME` and
  `-testKeyboardSpeech ribbon`.
- `ios/tests/KeyboardDictationTests.swift`: the rule, on Linux.
- `ios/README.md`, `docs/device-testing.md`: the notes for the above.
- `iphone.sh` here: judges a run by the keyboard's log as well as by the app's place (see "Tried and failed").

## Reproduced
- (a) Test iPhone (iPhone 15 Pro, iOS 27), a build with main's rule plus only the logging and the forcing switch. Each of
  the five forced problems (`notHere`, `didNotLoad`, `setAside`, `memoryWarning`, `noRoom`) logged
  `Dictate opens the app: noSpeech(...)`. See `iphone-before.txt` and `before.png` here.
- (b) `tests-before.txt`: 5 KeyboardDictationTests failed (7 failed assertions). `tests-after.txt`: all 37 pass.

## The iPhone 18 Pro on 2026-12-29
Not proven. There is no log from then. In the first load on the Test iPhone:
- the real microphone opened (no 3 s give-up);
- the lowest free memory logged was 70 MB (32 needed);
- taps during the load and after Cancel did not open the app;
- the load took 12.81 s.

A posted (not real) memory warning during the load, with a cancelled take still waiting, left the tap 1 s later working:
the model is only dropped when that take ends. From then the 5 minute rule would send every tap to the app. That fits
"right after a slow first load" best, so the 5 minute rule is the likeliest cause. A load that fails, or runs over its 60 s
limit, would look the same. All of them are fixed by the same rule.

## Decisions
- Ribbon 1 not downloaded also counts as a Ribbon 1 problem.
- Until it is known whether Apple's speech files are there, Apple counts as able. A take that gets no text stays in Recent.
- Low memory and the 3 s wait still open the app.

## Tried and failed
1. Run 1: the WebDriverAgent connection was reset.
2. Run 2: iOS refused the install once (IXErrorDomain 2), right after an uninstall.
3. Run 3 worked, but the script's verdict said "never opened" wrongly: the app had gone back to Notes by itself by the time
   it looked. `iphone.sh` now judges by the keyboard's log too (changed after run 3).

## Checks
- `tools/check.sh` passed.

## Not verified
- The fixed build on the iPhone: checked in `journal/2026-12-30-B13b1-dictate-stays-on-iphone/` (B13b1), where Dictate stayed in the keyboard in every case.
- A real memory warning in the keyboard.
- The person's iPhone 18 Pro.
- iOS 26.
- Dictate with neither Ribbon 1 nor Apple's speech files on a device. B13b1 forced it: the app opens, as it should.
- The 3 s wait and low memory were not forced on the iPhone. B13b1 forced both there (`lowMemory`, `shutMicrophone`), and they still open the app.
