# F44: holding space moves the cursor, as on Apple's keyboard

Held still for 0.35 s, the space bar becomes a trackpad on both the dictation keyboard and the full keyboard. There is a
haptic pop, the keys go blank, and the cursor follows the finger over the whole keyboard, sideways and by lines, and
further the faster the finger moves. A tick comes at each word start and line break, and one stop where the cursor
cannot go on. A tap still types a space, and letting go of the trackpad types nothing. Without Full Access it is silent,
but the cursor still moves. Checked in Notes and Messages on the Test iPhone, next to Apple's own keyboard.

## What changed

- `TrackpadCursor.swift` and `TrackpadHaptics.swift` are Hex's, moved out of `hex-files.txt`, so both keyboards compile
  the same copy (`fk_from_kb` in `build.sh`).
- `SpaceTrackpad.swift` is new: tap, hold, move and cancel. It follows Hex's `FullKeyboardEngine+Trackpad.swift`.
- `SpaceTouches.swift` is new: the space key's touches, taken from UIKit.
- `SpaceTrackpadFeedback.swift` is new: the haptics of both keyboards. A test build logs each one.
- `KeyboardSurface.swift`, its view model and `KeyboardViewController.swift` are wired to the trackpad. While it is on,
  the other keys of the dictation keyboard's key row take no touches. `FullKeyboardView.swift` sets `hapticsEnabled`,
  `onHaptic` and `onMovementKeepWarm`.
- `tools/wda.py` has a `held` command. `tests/SpaceTrackpadTests.swift` has 17 tests.
- Our changes to Hex's code, each marked "Ours":
  1. With a slow finger, the field's answer to each move reset the tick detector, so word ticks were lost.
  2. A line the field shows only once the cursor is in it gave no tick.
  3. On the iPhone, iOS says nil, not empty text, at the start or end of a line, so the stop never came in Notes or
     Messages.
  4. At a blank line, iOS shows only the line break before it (or nothing), and the cursor stuck there. The spec review
     found this.

## Decisions

- A slide that starts at once, before the hold, is a tap and types a space. Apple's keyboard does the same (checked).
  Before, the dictation keyboard started its trackpad on a slide.
- In the full keyboard with two or more languages, such a slide still switches the language, as before.
- iOS shares only the line the cursor is in, and does not say whether a line's edge is the text's edge. So the stop is
  also felt at the start or end of a line, where the cursor does stop.
- The top row and the Dictate strip of the dictation keyboard stay visible. They are not keys.
- Apple's keyboard has no ticks while the cursor moves, by Hex's notes (not checked here). Ours has Hex's.

## What went wrong on the way

- A SwiftUI `DragGesture` reported a finger that lay still only when it moved, so holding space typed a space and the
  trackpad never started. WebDriverAgent's finger does not tremble as a real one does. The space key takes its touches
  from UIKit now.
- WebDriverAgent leaves out a pause that a move follows, so `held` waits with a slow move to the same point.
- Text that a test writes from outside is not told to the keyboard, which then sees the text from before. So `iphone.sh`
  sets the cursor with a tap in the field instead.
- The iPhone's live log drops lines. A haptic missing from one line of the results is not proof that it was not played.

## Checked

- `iphone.sh` through `tools/device-test.sh --then` on the Test iPhone (iPhone 15 Pro, iOS 27), in Notes and Messages.
  Each of 14 gestures was made on each keyboard. A mark typed after each one shows where the cursor was.
- The start was 2:16 (line:column), in the text "one two three / four five six / seven eight nine".

| Gesture            | Ours (both keyboards) | Apple's Notes                    | Apple's Messages |
|--------------------|-----------------------|----------------------------------|------------------|
| hold only          | 2:16                  | 2:16                             | 2:16             |
| left 60 pt slowly  | 2:8                   | 2:8                              | 2:8              |
| left 60 fast       | 2:0 to 2:2            | 2:0                              | 2:0              |
| left 60, right 40  | 2:14                  | 2:13                             | 2:13             |
| up 22              | 1:13                  | 2:16 in one run, 1:13 in another | 1:13             |
| up 44              | 0:13                  | 1:13                             | 0:13             |
| left 60, up 30     | 1:9                   | 1:9                              | 1:9              |
| past the end       | 2:16                  | 2:16                             | 2:16             |
| up past the start  | 0:13                  | 0:13                             | 0:13             |
| to the very start  | 0:0                   | 0:0                              | 0:0              |

- Notes draws its lines further apart than the body font's line height that Hex's code assumes, so ours goes up a line
  a few points sooner there.
- Blank lines: `apple-and-blank-lines.txt`. Pictures: `held.jpg`, all with the finger down: the dictation keyboard in
  Notes, the full keyboard in Messages, and Apple's in Notes.
- The full keyboard run's log also has iOS's own "played feedback" lines.

- The final build: `results.txt`, every gesture on both keyboards in both apps. Each place is as in the table, and each
  kind of haptic (`latch`, `wordBoundary`, `lineBoundary`, `wallStop`) is in the log of each keyboard.
- Full Access off (`SILENT=1`), three slides on each keyboard: the cursor moved as before, and the log says "silent".
- `tools/check.sh` passes.

## Known limit

- Going down through two or more blank lines in a row that the keyboard has not seen yet: iOS shows the same for each, so
  the cursor can stop at the first one until the finger lifts. Going up works.

## Not verified

- How the haptics feel in a hand. The log says which were played.
- An iPhone 18 Pro.
