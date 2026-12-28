# F29: the first-run setup

The setup is built and passes the gate. It has **not run on the iPhone yet**: another project held the phone during this
session. F29a does that check, with `iphone.sh` in this folder.

## What changed

- New `ios/Sources/App/Onboarding`: `SetupStep` and `SetupDownload` (which step comes next, both downloads as one; tested
  on Linux), `Setup` (what is on the screen), `SetupView` and `TryItStep` (the screens).
- `SpikeApp` opens `FirstView`: the setup until it is done or left, then the home screen.
- The home screen has a "Continue setup" row until a dictation has landed, and asks for the microphone too.
- Settings has "Go through setup again".

## Decisions

- The step comes from what is done on the iPhone, not from a saved step. So a restart goes on where it was. Only "done"
  and "left" are saved.
- The free space is checked for both models together. Each download checks only its own.
- With no network the Download tap still counts: iOS starts the download when there is a network, and the screen says so.
- The try-it field waits for both models, so the first text comes polished. If cleanup fails, the setup says so and is
  not done.
- An app can't see whether Full Access is on until the keyboard has opened with it. The keyboard step asks the person to
  check it, and the try-it step says what to do when the keyboard asks for it.
- The setup takes the place of the home screen instead of being a sheet, so that the swipe screen can still cover it.
- Test builds take `-testFreeSpace BYTES`, as a test can't fill the iPhone.

## Checks

- `tools/check.sh` passes, with 13 tests in `OnboardingTests` and 5 in `HomeTests`.
- Simulator: the welcome in light look, `simulator-welcome.png`.
- The spec review found three things, all fixed: unpolished text ended the setup, a missing Full Access left the try-it
  step without a hint, and the waiting text was wrong while Ribbon 1 gets ready. The simulator picture is from before
  these fixes, which do not touch the welcome.

## Not verified

- Everything on the iPhone (F29a): it was locked by another project the whole time. `iphone.sh` was written but has
  never run, so it may need fixing too. No screenshots of the steps after the welcome exist.
- Large text sizes and small iPhones.
