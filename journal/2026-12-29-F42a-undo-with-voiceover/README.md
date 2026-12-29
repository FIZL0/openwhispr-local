# F42a: Undo with VoiceOver

With VoiceOver on, Undo on the dictation keyboard could not really be used (T23 found it). It was there for 10 s, nothing announced it, and when it went, VoiceOver's cursor jumped into the app behind.

## What changed

- With VoiceOver on, Undo stays for 30 s plus the time to read the text (12 characters a second). Without VoiceOver it is still 10 s.
- After the text, VoiceOver says "Undo is at the top of the keyboard."
- When Undo goes (its time is over, or it was used) with the cursor on it, the cursor goes to Dictate. On the full keyboard it goes to Close while a message covers Dictate.
- When Dictate turns into Done under the cursor, the cursor goes to Done. In run 3 a double tap on the Dictate the cursor had been moved to sent VoiceOver to the Debug screen in the app.

Code: `ios/Sources/Keyboard/VoiceOverCursor.swift` (new), `KeyboardViewController.swift`, `DictationStateMachine.swift`. Unit test in `ios/tests/KeyboardStateTests.swift`. GLOSSARY.md's Undo entry.

## Tried and failed

- SwiftUI's `@AccessibilityFocusState` stays nil in the keyboard, although `UIAccessibility.focusedElement(using: .notificationVoiceOver)` reports the button. So UIKit is used, and `.layoutChanged` is posted 0.1 s later.
- An announcement posted at the same moment as the insertion was lost in run 1 and spoken in run 2. So it is now posted 1.5 s later, queued.

## Checked

- `tools/check.sh` is green.
- On the Test iPhone (iPhone 15 Pro, iOS 27), with VoiceOver really on, `undo.sh` in this folder ran through `tools/device-test.sh`, 4 runs. The last run (final code) passed on the dictation keyboard and on the full keyboard: the announcement was heard; Undo was still there when touched after about 16 s; on expiry, "Dictate, Button"; double tap, "Done, Starting…"; double tap on Undo, "Dictate, Button".
- T23's `PARTS=undo` part, run last by the same script, gave the raw words back ("Um, so I think we should, uh, meet on Tuesday, no wait, …"). T23 had not verified this. In that part the caption reader only gave noise ("QY i").

## Known, left to F42b

After Done, iOS itself sometimes moves the cursor to Dictate (or to Close on the full keyboard). That cuts off the reading of the inserted text. Seen in runs 1 (full keyboard), 3 and 4; not in run 2. The Undo announcement then comes after the button's name.

## State

The last run was without `--keep`: the app, the keyboard and the data were removed from the phone. VoiceOver and the Caption Panel are off.

## Not verified

- That "The text has changed, so it was left as it is." is heard after the cursor moves. It is now said 1.5 s later; it was not produced on the phone.
- The exact length of Undo's time on the phone. Only the unit test checks it; on the phone it was over 30 s.
- Undo with a text of several sentences, and other VoiceOver speeds.
- VoiceOver in other languages.
- The iPhone 18 Pro.
