# The strip, keys and greys of the Dictation keyboard match Hex, checked on the Test iPhone (iOS 27) in every state

On the Test iPhone (iOS 27) the strip, the keys and the greys of the Dictation keyboard now match Hex, in every state we
could make. Buttons are 44 pt high, as the task asks; Hex's are about 34. The check was by eye on recordings, plus
measured greys and contrast.

## Pictures

Ours is on the left and Hex's on the right, unless it says otherwise.

- [beside-hex.png](beside-hex.png): at rest, then listening.
- [states.png](states.png), by row: rest, listening, processing and inserted with Undo, dark then light; two times the
  message after a failed cleanup; the error without a speech model, and no Full Access; a pressed mark, and a dark
  keyboard over a light app.
- [changes.png](changes.png): recorded frames, one column for each change (`strips.py`): Dictate to Done, Done to
  processing, processing to a message; then with Reduce Motion: start, and discard.
- [slow.png](slow.png): "Taking longer than usual…", dark and light. It can be read in full, but its line lies over the
  lowest, faintest dots of the grid. Seen in a throwaway build that shows it after 0.3 s instead of 3 s (`slow.sh`).
- [contrast.txt](contrast.txt): the output of `contrast.py`. The lowest text contrast is 4.5:1, on the
  picked half of iOS's own mode picker in a dark keyboard over a light app; everything else is 5.3:1 or more. Nothing below the top
  row is further from grey than 7 of 255, which is the light background's own tint.

## Greys

Measured in the dark, Hex first, then ours (grey value, 0 to 255):

| Part       | Hex | Ours |
|------------|-----|------|
| background | 31  | 31   |
| strip      | 42  | 42   |
| X          | 61  | 64   |
| Done       | 74  | 81   |
| Dictate    | 62  | 64   |
| keys       | 54  | 56   |

## What I built

- The strip is a 52 pt capsule. Its buttons are 44 pt high and sit 4 pt inside it. Each button is as wide as its words.
  The words keep their place while the width glides.
- Keys have a radius of 10 and are 42 pt high, 5 pt apart, with a 10 pt side margin. Delete is 44 pt wide and Return
  48 pt.
- "space" and the symbols are 16 pt.
- Straight quote marks on the keys, as Hex has. They were curly since F26c.

## Decisions

a. One look on every iOS version. So the older-iOS key colours and key edge from T14 are gone. The balloon before
   iOS 26 stays Apple's, per B3.
b. Undo is at the left end of the strip until F33b moves it.
c. The app icon's cursor lost its green. The task says no green anywhere. It is one line in AppIcon.swift, and F33b
   replaces the icon.
d. Done is a stronger grey only once the microphone is heard.
e. The words "tap Stop" in the Home screen and in Setup now say Done.
f. The spinner is a 44 pt circle.

## Tried and changed after watching recordings

- The waveform's bars were stretched during a glide, then spilled over the X: it is now clipped. F32's dots came in with
  a merge of main. They are not stretched, and the waveform is now 37 pt high, for 11 rows of dots as Hex has (was 9).
- With Reduce Motion, "Dictate" was cut off for 0.2 s because the width jumped. Now the whole strip cross-fades.
- With Reduce Motion, new symbols flashed the system's blue. Views are now made outside the animation.

## Runs

- Several runs on the Test iPhone. One stopped because WebDriverAgent did not answer. One failed because a rebuild had
  left out the test wav (OWL_TEST_WAV). The rest passed. The last full run is with the final code, after that merge.
- Before iOS 26: looked at in the iOS 18.5 simulator (light, dark, dark over light, language list), with an earlier
  state of this branch. Symbols and "space" were larger there. A dark keyboard over a light app there has a background
  of 101. By calculation, Dictate is about 4.2:1, and grey words (space, messages) about 3.1 to 3.4:1. Apple's own keys
  there are 3:1.
- Seen: every dictation of the repeated test speech with cleanup (Text Edit 0.8B) gave "Cleanup failed. Inserted the raw
  text." The raw text was inserted, as designed. The cause was not looked into: the test speech is one passage repeated.

## Found, filed

- An open keyboard keeps its dark colours when the iPhone turns light. Older than this task, and already filed: a note
  is on B4 (B5 was dropped as a duplicate).

- `LiveChunksTests` ran over its 300 s limit in `tools/check.sh` once while the disk was very busy, and passed when it was
  calmer. This task does not touch it. Filed as a task of its own.

## How to repeat

- The command at the top of `states.sh` runs the states.
- `LONG.wav` is `filler.wav` from journal/2026-12-26-F15a-keyboard-on-iphone, 13 times over, each followed by 0.6 s
  of silence.
- `contrast.py RUN` makes `contrast.txt`.

## Clean-up

`tools/check.sh` passed on the final code, merged with main. The Test app is removed. The iPhone is dark again and Reduce Motion is off, as before. The iOS 18.5 simulator, its
runtime and downloads are deleted, and so is the folder on the other machine.

## Not verified

- VoiceOver by ear. The names are in the accessibility tree: Discard, Done, Dictate, Undo.
- A 375 pt wide iPhone. The widths are by calculation: a message has at least about 144 pt beside Undo and Dictate.
- "Taking longer than usual…" in the finished app: processing took under 3 s even for 109 s of speech.
- The dots in the capsule before iOS 26: the simulator was looked at before the merge.
- With Reduce Motion, a second change within 0.2 s of the first: that cross-fade may start from the new state.
- The person's iPhone 18 Pro.
- iOS 17.
- The globe key in our row. iOS did not ask for it.
