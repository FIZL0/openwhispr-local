# F43: the go-back screen shows the real gesture

In progress. The drawn iPhone (`SwipeBackPicture.swift`) is written and the test build compiles. No picture of it has
been looked at yet, and no stroke has been tried on the Test iPhone yet.

## Left to do

- `strokes.py` on the Test iPhone: which strokes go back. Then put the one that does in `SwipeBackPicture.Stroke`, and
  correct its comment, which already says so. The iPhone was held by another project's task all this time.
- `simulator.sh`: 4 moments in light and dark, a small iPhone (13 mini, and an SE for the Home button's text), the
  largest text, Reduce Motion, and both screens (`TRIP=text-ready`).
- The drawn stroke from our own screen back to Notes, on the Test iPhone.
- GLOSSARY.md (Swipe screen), `ios/README.md` and `docs/device-testing.md` (`-testTripMoment`).

## Tried

- The Simulator took over 5 minutes to start with 3 GB of memory free, and the install did not end in the time there
  was. It was shut down again.

## Not verified

- Everything under "Left to do".
