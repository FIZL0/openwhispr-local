# The Dictation keyboard's colours follow the iPhone's look in Safari; F35b had already fixed it, B4 proves it

## Result

The bug is not on main any more. Commit f9173a6 is the build that was tested. F35b (commit 704bb24) removed the
faulty override when it replaced the keyboard's layout, and named B4's fault in its journal. No app code changed by B4.

## Cause

F26c's followField() set overrideUserInterfaceStyle from the field's keyboardAppearance. On the Test iPhone,
Safari's address field reports first 0 (default) for an instant, then 1 (dark) or 2 (light), matching the look at
opening. With the look changed while open, no log line came: iOS does not call the code that reads the field, so
the override stayed on the old look. iOS's look for the keyboard's window was right after each opening. For the
test field that asks for dark on a light iPhone, it was 2 (dark) after a first instant of 1. In the window's and
our numbers 1 = light, 2 = dark. In keyboardAppearance 1 = dark, 2 = light. So iOS's own look is what to follow;
main sets none itself.

## Before

Main's code cannot show the bug. So a throwaway build was made: main, plus F26c's override, plus a log line.
On the Test iPhone (iPhone 15 Pro), contrast.py failed in both of two runs, on the same two pictures:
light while open (Auto-detect 1.2:1, Dictate 1.2:1, ? 1.5:1) and dark while open (Auto-detect 2.0:1, Dictate 1.1:1).
before.jpg is the second run. The override was removed again and never committed.

## After

Main's unmodified code, same script: all 10 pictures pass. The lowest is 5.0:1 in the dark-asking field, and 5.8:1
in Safari. See after.jpg. Picture order in both runs, left to right, top to bottom: dark; turned light while open;
reopened inside Safari; opened again after Home; turned dark with Safari in the background; turned light in the
background; turned dark while open; reopened inside Safari; opened again after Home; the test field that asks for
dark on a light iPhone.

## Not reproduced

The report said the wrong colours also stayed when the keyboard was opened again. With the old override on today's
keyboard, that never happened, in three ways: field closed and opened inside Safari, after Home, and look changed
with Safari in the background. F32's own keyboard code was not rebuilt. The override that could cause it is gone.

## Why F26c's check missed it

It took light and dark pictures in the test app's own field, each opened afresh after the look was set. It never
changed the look with the keyboard open, and never used Safari. F35b's run did part of it (safari.jpg there), but
without what Safari reports, and without a light-to-dark reopen.

## Decision

No code change, as there is nothing left to fix. No unit test, as the fault needs iOS, Safari and a look change.
safari.sh and contrast.py are the repeatable check. contrast.py measures three texts against what is behind them,
and requires each to be light or dark like the globe, which iOS draws itself.

## How to repeat

- Run `tools/device-test.sh --out DIR --then journal/2026-12-29-B4-safari-look/safari.sh`.
- Then run `python3 journal/2026-12-29-B4-safari-look/contrast.py DIR`.

## Clean-up and process

Runs were without --keep, so the Test app and the Dictation keyboard are gone. The iPhone's look is dark, as before.
safari.sh was first written, then edited once through the shell. contrast.py was written through the shell. The
controller was put back with git show into the file, not with the edit tool the runner asks for.

## Not verified

- The person's iPhone 18 Pro.
- Safari text fields inside a web page. Only the address field was used.
- iOS automatic look change at sunset. The look was set through WebDriverAgent.
- iOS 17 to 26 in Safari.
