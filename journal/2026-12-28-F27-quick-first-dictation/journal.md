# F27: the first dictation is as quick as the later ones

Ribbon 1 now loads right after its download, and the voice detector loads when the session opens. How it works:
`ios/README.md`, "The dictation session".

iPhone 15 Pro, iOS 27, fresh download of Ribbon 1, a 16.9 s test wav, Raw, the same script (`iphone.sh`) on both builds
(`before.txt`, `after.txt`):

| Measure                                          | Before   | After    |
|--------------------------------------------------|----------|----------|
| Ribbon 1's load in the first session             | 10.83 s  | 0.15 s   |
| First dictation's speech gate                    | 0.29 s   | 0.05 s   |
| First dictation's text after stop                | 0.61 s   | 0.41 s   |
| Second dictation's speech gate                   | 0.04 s   | 0.04 s   |
| Second dictation's text after stop               | 0.38 s   | 0.38 s   |

The slow load (10.85 s) now runs right after the download. In both runs the first recording began over 40 s after the
session opened, so the 10.83 s was over by then. Someone who dictates and stops sooner waits for what is left of it.
The voice detector loaded in 0.24 s when the session opened.

## Choices

- The load is noted in the app's Caches, where Core ML is believed to keep its result (not checked). The note is per
  download, iOS version and app build, so an update does the load once more.
- New files `RibbonReadiness.swift` and `RibbonFirstLoad.swift`. `ModelDownloads.swift` needed no change, since its
  published states are watched.
- Delete is hidden while getting ready.
- A memory warning during the load lets it end. A load can't be stopped, and a second load would add to it.
- With too little memory, the load waits for the next opening of the app.
- The voice detector also loads when a transcription server is set. It does not load within a minute of a memory
  warning, or with less than the budget's margin free.

## Checked

- Linux tests: `tools/check.sh`, including the new `RibbonFirstLoadTests.swift`.
- iPhone 15 Pro, iOS 27 (`after.txt`, `getting-ready.png`):
  - A session started about 8 s into getting ready waited 2.78 s and ended with the same load (10.99 s in all). The
    voice detector took 2.59 s beside it.
  - The app was closed during the load. At the next opening it got ready (10.92 s), and not again at the one after.
  - Models showed "Getting ready…" (`getting-ready.png`).
- A spec review found three problems, all fixed before the iPhone run: an old model could stay loaded after delete and
  re-download, the voice detector ignored memory, and the script could pass on an old log line.

## Not verified

- The wait when memory is short, and a memory warning during the load, on the iPhone. The logic is in the code only,
  with no test on the device.
- Delete and re-download while a session is on.
- iOS suspending (rather than closing) the app during the load.
- Behaviour after an update of iOS or of the app.
- An iPhone 18 Pro, and iPhones before the A14: none here.
