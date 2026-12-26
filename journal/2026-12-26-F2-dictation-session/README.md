# F2: the app's dictation session and pipeline

The app now answers the dictation keyboard: it records in the background, transcribes with Ribbon 1, cleans up with
OpenWhispr Text Edit, and hands the text back. Code: `ios/Sources/App/Session/`. How it is built and what to watch
for: `ios/README.md`.

## Measured first: GPU or CPU in the background

iPhone 15 Pro, iOS 27, the app in the background (silent audio playing), 52 prompt tokens after the prefilled start,
33 reply tokens. Each figure is the mean of two runs, prompt plus reply.

| Threads | 2B plain | 2B with guessing | 0.8B plain | 0.8B with guessing |
|---|---|---|---|---|
| 2 | 1.76 s | 1.90 s | 0.89 s | 0.83 s |
| 4 | 1.61 s | 1.56 s | 0.89 s | 0.64 s |
| 6 | 1.63 s | 1.39 s | 0.97 s | 0.59 s |

- The GPU is refused in the background: `Insufficient Permission (to submit GPU work from background)`. The app was
  not killed; llama.cpp returned an error (`llama_decode` = -3), and the GPU backend stays broken after it.
- So cleanup always runs on the CPU, with all cores and guessing.
- Loading 2B took 0.16-0.20 s once its file was cached (0.62 s the first time). Working through the start of the
  prompt took 0.55-0.88 s, and happens while the person speaks. The app's footprint was 261-315 MB with 2B loaded.

## Checked on the test iPhone

iPhone 15 Pro, iOS 27, 2026-12-26. The bundled 16.9 s wav, started and stopped with the dictation keyboard in Safari,
the test app in the background. The text was inserted in Safari each time. The steps and times are in `app-log.txt`,
and the screenshot is `polished-inserted.png`, both in this folder.

| Mode | Text after stop | Speech gate | Transcribe | Clean up |
|---|---|---|---|---|
| Raw (first of the session) | 0.55 s | 0.28 s | 0.27 s | 0.00 s |
| Polished | 1.56 s | 0.03 s | 0.28 s | 1.25 s |
| Polished | 1.52 s | 0.03 s | 0.28 s | 1.21 s |

Both Polished runs gave 32 words. The target was about 2 s for 30 words: met.

- Memory: 1021 MB with Ribbon 1 and Text Edit 2B loaded, and 2355 MB still free.
- Loading: Ribbon 1 in 0.52 s, 2B in 1.24 s, and the prompt start in 0.34 s, all while recording.
- One take with the real microphone, app in the background: 15.2 s recorded, peak 0.013 (a quiet room). The speech
  gate said no speech was heard. The voice model was on the phone; the log does not say whether it or the low level
  decided.
- All three CPU builds ran on this iPhone, six threads with guessing, prompt plus reply: 2B base 1.64 s, dotprod 1.39 s,
  i8mm 1.39 s; 0.8B base 0.62 s, dotprod 0.55 s, i8mm 0.59 s.

## Choices

- **llama.cpp is built from source** (`ios/llama.sh`), not taken from the release. The release's CPU code uses none of
  the dot-product or matrix instructions. There are three CPU builds, for A12, A13 and A15 and later, and the app
  opens the best one the chip can run.
- **Guessing**: a cleaned-up text mostly repeats the transcript, so the transcript's next words are offered as guesses
  and checked in one step. A guess is kept only when it is what the model would have written, so the text is the same.
  On Linux with 2B, eight texts gave the same text with and without it; an 18-sentence one took 61 steps, not 657.
- **Stop messages are matched by dictation ID**, not by the time stamps of `DarwinStopRequest`. The ID is stricter, and
  a stop sent early would look stale by its stamp.
- **The link only opens a session.** A start message sent just before it starts the recording, so a link from another
  app records nothing by itself.
- **The model is loaded and the prompt start prefilled when a recording starts**, not when the session opens: the
  start of the prompt depends on that dictation's language. After a memory warning it also reloads by itself.
- **An interruption** (a call, Siri) ends the recording, delivers its text, then ends the session. Starting again by
  itself is F8.
- **A recording stops by itself after 5 minutes** and is still transcribed.
- The cleanup model loads only when it fits beside Ribbon 1 (`MemoryBudget.swift`); if not, the next size down.
- The Debug screen and `Documents/app-log.txt` hold steps and times, never the dictated text.

## Failed or changed on the way

- One llama.cpp file per compile: `src/models` needs upstream's unity build. It is compiled in batches of 16.
- `__isPlatformVersionAtLeast` was undefined when linking llama.framework: `Sources/Shared/availability.c` has it.
- Two threads (the fast cores only) was the first setting; six measured faster with guessing.
- The first tap in Safari showed iOS's question "Open in OpenWhispr Local?".
- Stop did nothing at first. iOS makes a new keyboard after the trip to the app, and the old one's dictation ID was
  gone. So the ID is now read from the app's session state.

## Changed after the review

- Stop now waits for the piece of sound the microphone is still filling (at most 0.2 s), so the last word is not cut.
- A microphone that gives no sound is an error now, and ends the session. It ended silently before.
- A missing speech model is said before anything is recorded. A transcription that fails is tried once more with the
  model loaded afresh.
- A new session waits until the last one's models are dropped, and a start that comes while a session ends is answered.
- Checked again on the test iPhone with these changes, without the voice model this time: Raw 0.32 s after stop, Polished
  1.60 s, and a take with the real microphone (14.2 s of a quiet room; the wait for the last piece took 0.11 s). The
  test app and its models were removed from the iPhone afterwards.
- One earlier run failed because two of this task's runs overlapped: the lock is by task name, so a second run of the
  same task gets it too. Start one only when the last has ended.
- Kept, although the task did not ask for them by name: the llama.cpp build and the guessing (both for the 2 s target,
  as the GPU cannot be used), the 5-minute limit (the recording is held in memory, so it needs one), and
  `app-log.txt` (the device test reads the times from it).

## Not verified

- Speech into the real microphone. Only a quiet room was recorded.
- An interruption by a call or Siri, and headphones coming or going during a recording.
- A real memory warning, and the step down to a smaller model on the phone. The Linux tests cover the logic.
- Text Edit 4B on a phone. Its memory need is an estimate.
- Real A12-A14 phones, and iOS 17-26. The CPU builds for the older chips ran, but on the A17 Pro of the test iPhone.
- The person's own iPhone 18 Pro.
- A dictation through the person's own server on the phone.
- The speed on older phones is unknown.
