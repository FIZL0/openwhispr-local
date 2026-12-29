# The X stays while the keyboard is processing, as Cancel

The code, the Linux tests and the docs are done. F34a ran `cancel.sh` on the test iPhone (iPhone 15 Pro) on 2026-12-29,
and it works; no app code had to change. See "On the iPhone (F34a)" below.

## What it does

- The round X of listening stays in its place through transcribing and cleaning, with VoiceOver's name Cancel.
- A tap puts the keyboard at rest at once, whether or not the app answers. No keyboard inserts that text later.
- The app stops the work and is ready for the next dictation at once, also when a model hangs.
- What was said stays in Recent: the words when they were heard, else the recording, with Try again.

## Decisions

- Before there are words, the recording is kept. The task names only "words already heard", but also says that a cancel
  by mistake loses nothing.
- Cancel is a flag of its own in the stop message (`isCancelled`), not `isDiscarded`: a Discard can reach the app just
  after a recording stopped by itself, and must still leave nothing.
- Only the newest stop message lies in the App Group, so a quick Cancel can take the place of the Stop before it. The
  app then ends the recording and keeps it.
- A cancelled ID is in a second shared list, `owl.keyboard.cancelled`. Without it the keyboard would delete a late text
  as already dealt with.
- A cancelled Ribbon 1 may be hanging or just working. The app lets go of it only if it has not returned 5 s after it
  began (30 s when it was not loaded yet: a first load takes 11 to 12 s). The next dictation records at once, but its
  transcription waits for that. The spec review found that it would otherwise hang behind the first one. The voice detector is small, so it is let go of at once.
- The keyboard's own recording has a Cancel too, while it waits for the last samples. It keeps the recording.
- A recording with no speech in it is kept as well when it is cancelled before anyone has listened to it.

## Changed in an older test

"a stretch that hung during the recording is let go before the whole recording is run" now expects the transcriber to be
let go of twice: the first stretch, cancelled at once, still hung when it was looked at again.

## On the iPhone (F34a)

- `cancel.sh` passed twice: first as F34 wrote it, then with stricter checks. The checks read which step the cancel hit
  from the app's log; Recent has the raw words, and Try again turns the kept recording into text. The second run also
  cleaned the iPhone up. Command: `tools/device-test.sh --wav journal/2026-12-26-F15a-keyboard-on-iphone/filler.wav
  --then journal/2026-12-29-F34-cancel-while-processing/cancel.sh`
- The X is in the same place while listening and while processing: screenshot pixel 111 2097 both times. While
  processing, the source has label="Cancel".
- Hung transcription (`-testSpeechHangs`): the app log goes transcribing -> ready on Cancel. The keyboard is at rest and
  nothing is inserted. The next dictation was inserted, begun about 3 s after the cancel in the first run and 6 s in the
  second, about 1 s after its Done. Recent had the recording (0:08), and Try again turned it into text.
- Real Polished dictation: the task expected a tap on X right after Done to land in transcribing. It landed in cleaning
  both times. Transcription takes under 0.2 s, the app acted on the cancel about 0.5 s after Done, and cleanup takes about
  0.9 s. Nothing was inserted 8 s later, and the next dictation was inserted. Recent had the words as heard: "Um, so I
  think we should, uh, meet on Tuesday, no wait, on Wednesday at 3. ..."
- The log says "the voice detector took too long" after cancelling the hung one. That is only the log line for letting go
  of the voice detector, which Cancel does on purpose; nothing had timed out.
- Pictures, from the second run: [the hung one](hang.jpg): listening, processing, processing after some seconds,
  cancelled, next dictation inserted. [the real one](real.jpg): cancelled; 8 s later, still empty; the next
  dictation inserted; Recent; Recent after Try again.

## Not verified

- A cancel during a real (not hung) transcription: at under 0.2 s it is too short to hit with a tap.
- Speech from the real microphone: the input was filler.wav.
- VoiceOver by ear, and the iPhone 18 Pro.
- A hang inside Core ML itself. The tests use a stand-in that never returns.
