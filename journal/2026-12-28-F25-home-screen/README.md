# F25: the home screen

The test screen is replaced by the finished app's home screen. Checked on the test iPhone (iPhone 15 Pro, iOS 27).

## What changed

- New `ios/Sources/App/Home`: `HomeView`, `HomePrompt` and `TestPage`. `HomePrompt` is tested on Linux in `ios/tests/HomeTests.swift`.
- Deleted `CleanupTest`, `RibbonTest`, `ModelDownload` and `SpikeLog`.
- The test input line now goes to `app-log.txt`. `ModelDownloads` uses `ModelFiles.folder`.
- `SettingsRow` stays, so downloads that iOS kept going are still picked up.
- The app no longer starts llama.cpp's Metal backend at launch. Only the old test screen did that.
- `SpikeApp.swift` keeps its name, because F29 lists it.

## Decisions

- The test field shows only in a test build opened with `-testPage` (`open_app` gives it). Otherwise a test build shows the real home screen.
- The test page takes the place of the upper part of the screen, so rows that other test scripts tap (Debug) stay on screen.
- The home screen asks for a cleanup model when Polished is on without one.
- It says "Finish the keyboard" when the dictation keyboard was never opened with Full Access.
- Nothing is asked about models until their state is known, just after launch.

## Found on the way

- The spec review found that during a meeting the screen said the microphone is off. It now says "Recording a meeting".
- The first full iPhone run stopped when WebDriverAgent dropped the connection twice while typing. That was the tool, not the app. The same build passed the next run.

## Checks

- `HomeTests`: 5 pass. `ios/build.sh --compile` passes.
- `tools/device-test.sh --then iphone.sh` (in this folder) passed: prompts appear and go, download progress, each row opens its screen, microphone on, a meeting, and no test page without `-testPage`.
- The phone was put back: app and its data removed.

## Pictures

- `iphone.png`: top row, nothing set up, no models, downloading, no cleanup model. Bottom row, all set up, microphone on, meeting, and the keyboard setup screen the row opens. All dark.
- `simulator-light.png`: nothing set up, light look. Taken before the Meetings icon was made narrower.

## Not verified

- The "Finish the keyboard" row on the phone. HomeTests covers when it shows; only the wording is left.
- A paused or failed download, a paused meeting, and the listening and writing states. The script did not reach them.
- Large text sizes and small iPhones. F24 looks at those for every screen.
- Follow-up (C2): `ribbon-sample.wav` is still in the build for people.
