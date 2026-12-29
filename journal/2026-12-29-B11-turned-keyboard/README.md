# B11: the full keyboard follows when the iPhone is turned

result: fixed; checked on the Test iPhone (iPhone 15 Pro, iOS 27) in Notes.

## Before

Main, commit 20645ec, no code changed: reproduced. The check failed on main.

`turn.sh` was run on that build. It recorded the heights of the keyboard's own view, in points. They should be 253
upright and 204 turned for the letters and the panel, and 297 and 248 for the search. Failing, 6 readings:

- letters and panel, opened upright, then turned: 253 (not 204)
- search, opened upright, then turned: 297 (not 248)
- letters and panel, opened turned, then upright: 204 (not 253)
- search, opened turned, put upright, turned again: 297 (not 248)

Turned, an empty band lay over or under the keys. Upright, the keys were squashed. See before.jpg.

The height check at the end of turn.sh was written after those runs. Run on their saved heights, it fails with exactly
these 6 lines.

## Cause

The size class changes before the view is laid out. So `followScreen` in `FullKeyboardView.swift` compared the new
`preferredHeight` with itself, saw no change, and did not tell `FullKeyboard.followHeight`.

## Fix

- `followScreen` tells the host at every layout. `followHeight` does nothing when the height is the same.
- `followHeight` also gives the new height to More languages, which lies over the keys.
- `ios/patches/hex-turned-emoji.patch`: with only the height fixed, the turned emoji panel still had its first column
  scrolled out of view, and emoji of two sizes (seen in the first run after the fix). Now the grid is redrawn and the
  first emoji in view stays, also after several turns (a column has 4 emoji upright and 3 turned, so without
  remembering that emoji the grid would slip back at each turn; found by the review).

## After

turn.sh, with the height check and more states added: all 24 heights right, passed. See after.jpg.

more.jpg has the rest: the letters, the panel and the search turned the other way round (WebDriverAgent was asked for
landscape right); the panel at Food and drink; More languages; and the panel scrolled to the middle of Food and drink,
turned and put upright three times: the first and the third time show the same emoji.

tools/check.sh: passed.

before.jpg and after.jpg have three rows. Row 1: opened upright, then turned (letters, panel, search). Row 2: opened turned.
Row 3: upright, the three opened upright, then the three opened turned and put upright.

## About "still broken after B5"

B5 was about the keyboard's colours when the look changes from dark to light. It was dropped as a duplicate of B4
without being built. Its check never turned the iPhone, so it could not see this. Neither could F26c's (light and dark
screenshots, upright). The real earlier gap: F36a1 listed the turned iPhone as not verified.

## Tried and failed

The first run after the fix stopped in turn.sh itself: after More languages, the Dictation strip needs a second Close.

## Decisions

- Keep the emoji in view, rather than go back to the start of the panel.
- No unit test. The fault needs UIKit's order of events on a turned iPhone, so turn.sh is the repeatable check.

## How to repeat

`tools/device-test.sh --then journal/2026-12-29-B11-turned-keyboard/turn.sh`. It turns the iPhone upright at the end,
also after a failure.

## Clean-up

The runs were without --keep, so the app is off the iPhone. The iPhone is upright.

## Not verified

- Turning during a dictation, or while an accent menu or key is held down.
- The iPad, the iPhone SE and the iPhone 18 Pro (no such device here).
