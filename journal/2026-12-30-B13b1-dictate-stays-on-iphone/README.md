# B13b1: Dictate stays in the keyboard, checked on the iPhone (2026-12-30)

On the Test iPhone (iPhone 15 Pro, iOS 27), Dictate stays in the dictation keyboard after B13b's fix. It does; no product
code had to change. Every case passed on this branch (`after.txt`, picture `after-didNotLoad.png`, both in this folder).

## Before
B13b's own before run (`iphone-before.txt` in its folder) opened the app for the same five forced problems. This run adds the new cases.
The same script on the kept build from commit f3437a4 (main's rule from before B13b, plus logging): `before.txt`.
This one FAILED. The app opened for `notHere`, `didNotLoad`, `setAside`, `memoryWarning` and `noRoom`, and, new, for a
memory warning posted to a keyboard with Ribbon 1 loaded, then a tap: `Dictate opens the app: noSpeech(memoryWarning)`.
That last one had no forcing switch, so it shows that the 5 minute rule B13b called the likeliest cause does open the app.
It is still not proven to be what happened on the person's iPhone 18 Pro.

The review's guess that main opens the app in "warning during the first load, wait for 'Ribbon 1 loaded', tap again" did
NOT come true. The old build stayed there too, because the take that was waiting loads Ribbon 1 again at once (0.13 s).
The app opens when the warning comes with Ribbon 1 loaded and no take under way.

## After
The same cases never opened the app. The test wav's text was in the note for each of the 6 problem takes (none and the
five) and for the take after the memory warning. These stayed in the keyboard too (the real microphone, so their text
was not checked):
- during the first load (13.43 s);
- after Cancel in it;
- after a memory warning in it;
- in the same keyboard once Ribbon 1 had loaded after that warning;
- after Cancel once the first load was done.

## Still opens the app
What must still open the app does, with its reason logged:
- `lowMemory(20)`, forced with a switch;
- `no microphone after 3.0 s`, forced with a switch;
- `noSpeech(didNotLoad)` with `-testKeyboardSpeech ribbon`.

## Changed
- Two more names for the test-build launch argument `-testKeyboardProblem`: `lowMemory` (as if iOS left the keyboard
  20 MB) and `shutMicrophone` (a microphone that never opens). In `ios/Sources/Shared/TestInput.swift`,
  `KeyboardTestCapture.swift` and `KeyboardViewController.swift`.
- `iphone.sh` in the B13b journal folder: the new cases, a check of each take's text, and one more try when
  WebDriverAgent drops a touch on the way back to Notes.

## Tried and failed
- Run 1 ended at the `didNotLoad` case: WebDriverAgent closed the connection during a touch (a known gotcha). All cases
  before it had passed.
- Run 2 passed whole.
- In the old build's run the app recorded the room's real speech after it opened (the microphone is real there), so those
  texts are left out of `before.txt`.
- The old build does not know the two new switches, so its "under 32 MB" and "microphone" lines mean nothing.

## Checks
- After run 2 (from the review) `iphone.sh` got a stricter text check, the wav's words "what is net new", and a clearer last
  line. The 7 texts in `after.txt` pass that check; the script was not run again on the iPhone for it.
- `tools/check.sh` passed.

## Not verified
- A real memory warning from iOS in the keyboard. Only posted ones were tried; iOS 27 refuses to send one from Linux.
- Real low memory and a real microphone failure. Both were forced by a switch.
- The takes in the first load had only the room's sound, so their text was not checked.
- The person's iPhone 18 Pro.
- iOS 26.
