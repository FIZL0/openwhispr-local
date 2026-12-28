# T12: low memory while Getting ready

This runs the check that F27 skipped: a memory warning, or too little memory, while Ribbon 1 is Getting ready on the
Test iPhone (an iPhone 15 Pro, iOS 27). The app behaves as F27 designed. No fault was found in it.

## Choices

- Real filled memory, not a faked number. `-testFreeMemory MB` fills the app's memory with random data until iOS allows
  only MB more. So iOS's own limit and its warnings are tested.
- One download serves several openings. An app closed in the middle of a load must do the whole load again (F27), so
  parts 1 and 2 share a download. Parts 3, 4 and 5 each delete Ribbon 1 and download it again.
- The 12 to 13 s wait in part 4 is left as it is. It is F27's design that a dictation always loads Ribbon 1, and no words are
  lost.
- The log says "still loading" for a warning during the load, not "not loaded". The "Ribbon 1 is ready" line has the
  memory in use.

Added: `ios/Sources/App/TestMemory.swift`, and the launch argument `-testFreeMemory MB` (test builds only).

## Checked

- `tools/check.sh` passed.
- The Test iPhone run, with `iphone.sh` (`app-log.txt`, `parts-1-4-5.png`). All five parts passed:
  1. 903 MB free, under the 1000 MB budget. Ribbon 1 was not loaded (NoRoom), and Models shows "downloaded".
  2. The next opening got Ribbon 1 ready. A stand-in memory warning came during the load. The load went on to its end
     (11.71 s), and then Ribbon 1 left memory: 39 MB in use, 7 s later. A session within the minute did not load it
     ahead. The dictation loaded it, and its text came 1.14 s after Stop.
  3. A session waited for the same load, and a warning came. Both ended together, 11.06 s after the load began. Ribbon 1
     was dropped at once, though the session was on (63 MB in use). The dictation's text came 0.50 s after Stop.
  4. 903 MB free, and Ribbon 1 never made ready. A dictation loaded it at Stop. All 32 words came, 12.48 s after Stop.
     iOS sent two real memory warnings, and 216 MB was free at the least. Then Ribbon 1 left memory.
  5. 1023 MB free, just over the budget. Ribbon 1 was ready after 11.32 s. iOS sent two real warnings, and 382 MB was
     free at the least. Then Ribbon 1 left memory.
- iOS did not end the app in parts 4 and 5: the memory filled at launch was still in use afterwards (2493 and 2368 MB).
- An earlier full run gave nearly the same numbers. The spec review found that it did not show whether the app lived on
  or Ribbon 1 left memory in parts 4 and 5, so the script now checks both, and that iOS sent warnings of its own.

## Failed on the way

- Run 1 stopped because the script counted a warning too late. The app was right.
- Run 2: WebDriverAgent refused connections. `iphone.sh` now starts it again before each opening.
- Run 1's clean-up failed because WebDriverAgent had closed the connection. The last run's clean-up passed.

## Not verified

- A dictation with less free memory than Ribbon 1 needs (under about 700 MB). iOS may end the app there.
- Memory taken by other apps, rather than by ours.
- A cleanup model. All dictations were Raw.
- An iPhone 18 Pro, and iPhones before the A14: none here.
