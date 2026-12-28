# R4: dictate from the keyboard without opening the app

## How the spike was made
Throwaway copy of `ios/` outside the repo (its own sources are kept in `spike/` here):
- Hex's `ios/HEXKeyboard/KeyboardWebCapture.swift` (MIT, github.com/anomalyco/hex) copied, only `WarmStartTimeline`
  replaced by two small stubs.
- `KeyboardViewController.swift` replaced by one button per measurement; `SpikeModels.swift`, `SpikeLog.swift` added;
  `SpikeApp.swift` got launch options `-spikeMic`, `-spikeModels`, `-spikeClean`.
- `LlamaEngine.swift` and `Guesser.swift` moved to `Sources/Shared`, and `build.sh` links FluidAudio and llama.cpp
  into the keyboard too (`-rpath @executable_path/../../Frameworks`).
- `ios/build.sh --device` in the copy: it builds and links.

## Log
- 2026-12-28: iPhone 15 Pro was locked by other tasks; spike built, waiting for the phone.

## Not verified
- Everything on the phone (not yet run).
