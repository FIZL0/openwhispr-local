# F16: models leave memory when they are not needed

The cleanup model leaves memory when idle, both models leave after a memory warning, and Ribbon 1 is checked before it
loads. How it works: `ios/README.md`, "The dictation session". The memory probe was already copied (T1).

## Choices

- F2's budget (`MemoryBudget.swift`) is extended, not doubled. The step-down stays in `DictationPipeline`.
- The cool-down is 60 s, not upstream's 5 minutes: the app may use far more memory than a keyboard. It keeps out the
  size that was dropped and larger ones. With nothing smaller, Polished gives the raw text in that minute. Ribbon 1
  always loads when a dictation needs it.
- A warning while recording drops the cleanup model at once; while transcribing or cleaning, after the text is there.
- "Free memory after" defaults to 5 minutes, as in Handy. The session also ends after 5 by default, so out of the box
  the setting changes nothing until one of the two is changed.
- Before the A14, Ribbon 1 runs on the CPU, as in Dictus. The 600 MB budget for it is Dictus's figure, rounded up.
- The repair downloads nothing: it only makes Settings offer Ribbon 1 again. It finds missing files, not files that are
  there but corrupt.

## Checked

- Linux tests: `ResidencyTests.swift`, three new cases in `SessionControllerTests.swift`, the setting in `CoreTests.swift`.
- `ios/build.sh --compile`.
- iPhone 15 Pro, iOS 27 (`app-log.txt`, `settings.png`): with 2 minutes set, Text Edit 0.8B was dropped 120 s after a
  dictation. The next one loaded it in 0.17 s while speaking, and its text came 0.86 s after stop (1.10 s before). The
  16.9 s wav was transcribed in 0.33 s with one stretch at a time.

## Failed on the way

- iOS refused CoreDevice's `sendmemorywarningtoprocess` (error 2). Test builds now take a Darwin notification instead
  (`docs/device-testing.md`, section 5).
- Two more iPhone runs with that trigger (`iphone.sh`) stopped before reaching it: WebDriverAgent closed the
  connection, once while the models downloaded and once while typing. The cause was not found.

## Not verified

- A memory warning on the iPhone, and the minute after it: the runs above stopped too early. Linux tests cover the logic.
- A damaged Ribbon 1 on the iPhone (the last part of `iphone.sh`), for the same reason.
- The code changed after the good iPhone run (log lines, the test trigger, `RibbonTest.swift`) was only compiled.
- iPhones before the A14, and an iPhone 18 Pro: none here.
- A warning while a meeting summary is written does nothing yet: F30.
