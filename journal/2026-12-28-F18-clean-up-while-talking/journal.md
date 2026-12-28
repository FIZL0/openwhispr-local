# F18: clean up while the person is still talking

A setting, "Clean up while I talk" (Settings > Dictation, off by default). Built and tested on Linux. It has not run on an
iPhone yet: the timing there is F18a. How it works: `ios/README.md`, "The dictation session".

The iPhone timing was done later, in F18a, with its own folder: `journal/2026-12-28-F18a-clean-up-while-talking-on-iphone/`.

## Choices

- A recording is only cut in a clear pause, never by the clock. ThumbFree cuts at 14.5 s at the latest, which can split a
  word. Here a stretch without a pause just gets longer.
- A pause is found by loudness: 0.5 s of quiet from 8 s on, 0.3 s from 12 s on. Quiet means near the room's noise and at
  least 15 dB under the voice. In a loud room nothing is cut, and the dictation runs as with the setting off.
- "Late" is 5 to 15 s after Stop, by how fast the earlier stretches were. Then the whole recording is run.
- A stretch with speech but no words, or whose cleanup failed, also means the whole is run.
- Raw uses it too: its stretches are only transcribed. Raw with only a cleanup server set still counts as on the phone.
- The person's own cleanup prompt is applied to each stretch. A prompt that asks for a summary would give one for each.
- A memory warning after Stop lets the dictation finish first, as with the setting off. While recording it stops the work.
- `DictationPipeline.swift` changed a little: a stretch that is stopped no longer makes it forget a loaded model (found in
  the review).
- The log's timings line ends with how it went ("clean up while talking: ...").

## Checked

- `ios/tests/LiveChunksTests.swift`: splitting, joining, on, off, own servers, a stretch that fails or hangs, silence, a
  lone filler, a late last stretch through the whole session, the raw text saved before the last cleanup, Discard, a memory warning while recording.
- The test app builds and signs for the iPhone (`ios/build.sh --device`).

## Failed on the way

- The iPhone was in use by another task (F26c), so the run waited and was stopped before it began. `iphone.sh`, `talk.txt`
  and `make-wav.py` are ready for F18a. `iphone.sh` has never been run.

## Not verified

- Anything on an iPhone: the time from Stop to text with the setting on and off, how the joined texts read, whether the
  recording and the waveform stay smooth while the models work, and the look of the Settings row (F18a).
- The pause limits with real voices and rooms: the Linux tests use tones.
- An iPhone 18 Pro: none here.
