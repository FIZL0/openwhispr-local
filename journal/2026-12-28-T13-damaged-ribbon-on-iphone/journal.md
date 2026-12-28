# T13: a damaged Ribbon 1 on the test iPhone

With its encoder's weights gone, the app log says "Ribbon 1 is damaged and has to be downloaded again" and Models offers
Download Ribbon 1 again. No fault was found in the app.

## Choices

- `-testDamageRibbon` (test builds only) is a launch argument of its own, beside `-testReset` in `TestInput.swift`. It
  needs one line in `SpikeApp.swift`, before the session starts.
- F16's `iphone.sh` runs only its last part with `ONLY=damaged`, so this check needs one download and no dictations.
- Its download step now starts WebDriverAgent again when it ends, as T12's script does.

## Checked

- iPhone 15 Pro, iOS 27: `ONLY=damaged tools/device-test.sh --then journal/2026-12-28-F16-model-residency/iphone.sh`
  passed at the first try, clean-up included (`app-log.txt`, `damaged.png`).
- `tools/check.sh`.

## Not verified

- The earlier parts of `iphone.sh` (idle, memory warnings) were not run again: only the last part was asked for.
- Downloading Ribbon 1 again after the damage: the check stops at the offer.
- A dictation while Ribbon 1 is damaged. The log shows the session still says "ready" then.
