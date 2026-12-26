# 2026-12-25 F11: speech gate

Before a dictation is transcribed, `ios/Sources/Core/SpeechGate.swift` decides what happens to it: it is dropped,
it is marked as holding no speech, or it is transcribed with its long pauses cut out.

## What was done

- `ios/Sources/Core/SpeechGate.swift`: `SpeechGate.check(audio, scores, frameSamples)` gives `discard` (under 0.3 s),
  `noSpeech`, or `transcribe(audio)`.
  - `SpeechSmoother` is Handy's `push_frame`: pre-roll 450 ms, onset 60 ms, hangover 450 ms, threshold 0.3.
  - `SpeechLevels` is upstream's no-speech check.
  - A clip is padded with zeros at the end to 1.5 s, as Hex does.
- `ios/tests/SpeechGateTests.swift`: 18 tests with synthetic frames.
- NOTICE entry for the port.
- `ios/README.md`: a line for the file in the `Sources/Core` list.
- Nothing calls it yet. The app session (F2) will.
- Notes for F2 (calling the gate) and F4 (downloading the voice model) are added to the plan.

## How it was checked

- `tools/check.sh` passes, including the iOS compile.
- The tests use synthetic frames. They do not use real speech.

## Found

- FluidAudio's `VadManager` gives one score per 4096 samples (256 ms), not per 512 as the task said. So the frame
  size is a parameter. The times are rounded up to whole frames. With 4096, the pre-roll and hangover are 2 frames
  (512 ms) and the onset is 1 frame. 512 is tested too. So with FluidAudio's scores a single frame with voice starts
  speech, and a click the detector scores 0.3 or more is not filtered out by the onset. This errs on the side of
  keeping audio.

## Decisions

- When there are usable scores, they alone decide. A whisper they hear is kept, even under -48 dB. Loud noise with
  no voice is `noSpeech`.
- The level check decides only when there are no usable scores: none, the wrong count, or numbers that are not
  finite. Then nothing is cut out of the recording. A failing voice detector never loses a dictation.
- Upstream's own 250 ms too-short rule is left out. The 0.3 s discard covers it.
- Upstream's third condition is kept: under 160 ms of speech, under 8 % of the take, peak under -34 dB, and average
  under -45 dB. It is the only use of the noise floor and the threshold.
- Handy's tail report is left out. It is only a diagnostic.

## What failed

Nothing.

## Not verified

- Real speech, and the real scores of FluidAudio's voice model. No app session exists yet (F2).
- Whether the level limits suit the iPhone microphone. Upstream says raw capture without voice processing is about
  25 dB quieter.
