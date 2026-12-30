# F45: selecting text from the keyboard

No. A second finger cannot start real text selection while the Space trackpad moves the cursor, as on Apple's keyboard.
The keyboard has no way to set a selection. Marked text shows a highlight, but it deletes and retypes the person's text,
and the careful way to extend it changed the text in Safari. So no app code changed, and Hex's two-thumb selection stays
off. The table and the reasons are in [the research note](../../docs/research/keyboard-selection.md).

## What was done

- Tried the calls that could set a selection from the keyboard, in Notes, Messages and Safari on the Test iPhone
  (iPhone 15 Pro, iOS 27), with the Dictation keyboard.
- Tried marked text, then two ways of extending it.
- Logged the field's text after each attempt (`results.txt`) and what the keyboard was told (`probe-log.txt`).

## Decisions

- The rule from 2026-12-29: it counts only if it is like Apple's, with no substitute. "Works in all three" is not met
  (Safari), and the extension changes the person's text. So nothing was built, and there is no `SpaceSelectionTests`.
- If Apple adds a call that sets the selection on `UITextDocumentProxy`, look again.

## What went wrong on the way

- The probe first took the device script's own Space tap.
- The negative-range case crashed the keyboard, so Messages had to be run again. Run 6 stopped after its third case when
  WebDriverAgent dropped the connection. The draft it left in Messages was deleted afterwards.
- That case was taken out of `SelectionProbe.swift`.

## Files in this folder

- `iphone.sh`: runs the probe through `--then <file>`. `CAREFUL=1` for the careful cases, `APPS=...` to pick apps.
- `SelectionProbe.swift`: for a test build only, in `ios/Sources/Keyboard/`. It starts at careful-left, for `CAREFUL=1`;
  set `first` to 0 for the other cases.
- `probe.patch`: the probe's hook on space.
- `results.txt`: the field's text after each attempt.
- `probe-log.txt`: what the keyboard was told.
- `unmarked.jpg` (after `unmarkText`; Notes, Messages, Safari: 1 s later, at once, and with a part selected).
- `marked.jpg` (Notes, Messages, Safari), `safari-extending.jpg`, `notes-bold.jpg`.

## Not verified

- An iPhone 18 Pro.
- The probe and script after their last tidy (where the list starts over, the crash case out of the names): not run again.
- Apple's own two-finger gesture as a comparison. WebDriverAgent's two fingers typed letters instead.
- What one Undo does after it. A press in Notes changed nothing visible.
- Mixed bold and Undo in the careful version in Messages.
- The full keyboard separately. It uses the same proxy.
