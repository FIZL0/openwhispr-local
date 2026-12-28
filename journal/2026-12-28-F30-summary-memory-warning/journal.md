# F30: a memory warning stops the Summary model during a meeting summary

A memory warning now stops the Summary model while a meeting summary is written. The summary waits until 60 s after the
last warning, then it is written. Works on the Test iPhone.

## Choices

- A class of its own, `SummaryResidency.swift`, around `ModelResidency`, shared by the finisher and the
  writer, so Linux can test the wait.
- It blocks loading after any warning, even one that came before the summary began, since a summary can wait.
- The try is taken back only for the wait, which starts 3 s after the warning, once the model is freed. An app that iOS
  ends right at the warning still counts, so a crash loop still ends after 3 tries.
- After 3 warnings in one request the summary stops with the existing "Not enough free memory" message and is tried
  again when the app opens. This was not asked for. Without it, a phone where every load brings a warning would loop
  for ever.
- The writer also checks before it loads, for a warning that lands just before a request.

## Checked

- Linux tests: three new cases in `MeetingSummaryTests.swift`. No warning: no wait. The wait counts from the last
  warning. A deleted meeting ends the wait.
- `tools/check.sh` passed.
- Test iPhone, iOS 27, Qwen 3.5 2B, with `iphone.sh` in this folder (`app-log.txt`, `waiting-and-summary.png`): the
  warning came at 05:48:59, about 6.6 s after the speakers were found, with 315 MB in use. The wait ran from 05:49:02.
  The summary went on at 05:49:59.9 and was written at 05:50:17, 84.7 s in all. Without a warning it takes about 17 to
  19 s (F6a's journal).

## Failed on the way

- The first iPhone run stopped because WebDriverAgent closed the connection (connection refused) during the model
  downloads, as in F16's runs. The cause was not found. `iphone.sh` now starts WebDriverAgent again.
- The brief named `memory-warning.py`. There is no such file. The warning is sent with `pymobiledevice3 notification
  post` (`docs/device-testing.md`, section 5).

## Not verified

- A real memory warning from iOS. The test build's stand-in posts the same notification.
- Three warnings in one request, and that `tries.json` does not count the wait, on the phone. Both are read in the code
  only.
- A warning during a summary with the app in the background.
- A long meeting with several parts.
- An iPhone 18 Pro: none here.
