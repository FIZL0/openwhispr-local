# B8: a meeting's transcription that could wait for ever

`MeetingTranscriber.run` called Ribbon 1 and the voice detector with no time limit. One call that never returned left the
meeting on Transcribing, and every later **Chunk** undone. Now each call has a limit, what hangs is let go of, and the
chunk counts as failed, so the retry that was already there goes on.

## Reproduced on main, before the fix

`HangTests.swift` (in this folder) uses only what main had: a meeting of 20 s, with a voice detector and a Ribbon 1 that
never return the first time. Build it from `ios/` with the sources that `tests/MeetingTests.swift` names, in place of it.

On main it fails:

    expected the run to end; after 150 s: DeadlineExceeded()     (the test's own limit, not the app's)
    chunks: []

After the fix it passes, with the app's own limits:

    the run ended after 38 s
    chunks: ["failed", "heard"]

`MeetingTests` has the lasting cases, with short limits.

## Choices

- The limits are those of a dictation (`SpeechLimits`).
- Only time in which the app runs counts (`withDeadline(step:)`). iOS suspends the app in the middle of a chunk when the
  person leaves it during a long transcription. A plain timer would be over at once when they come back, and a good chunk
  would be marked as failed. The test stops its own process for 1.5 s; with a plain timer it fails.
- What hangs can keep its memory. So after 2 hangs of the voice detector the run goes on without it, and 3 hangs of
  Ribbon 1 in a row end the run, also when it skips failures. Without this, a Ribbon 1 that always hangs would take over
  a minute for each chunk of a long meeting, and one more model in memory each time.
- After two runs that hung while the meeting is recorded, the next one waits for the end of the recording.
- When the server heard nothing and Ribbon 1 then hangs, the chunk is failed, not silence.

## Spec review

Fixed: a wrong file name in `HangTests.swift`, and the README said that hangs are few, where only hangs in a row are
limited. Kept, though the task did not name them: the caps on hangs, `step` in `withDeadline` and `lengthShare` in
`SpeechLimits` (for the tests). Without the caps the retry would add a hung model for each chunk of the meeting.
The count of runs that hung is not reset by chunks that worked in between: the memory of a hang stays all the same.

## Found by reading, filed

Finding the speakers and writing the summary on the phone have no limit either (B9).

## On the Test iPhone (iPhone 15 Pro, iOS 27)

`iphone.sh` recorded a meeting of 41 s in a test build, with a Ribbon 1 whose first transcription never returns
(`-testSpeechHangs`). `app-log.txt` and `iphone.png` are from that run. Ribbon 1 was let go of about 84 s after the first
chunk was there (the limit is longer while it is not loaded). A fresh one then did the rest in half a second. The screen
says "This part could not be transcribed." at 0:00, and has the text of the other four chunks. The script passed, and the
app was removed again.

`tools/check.sh` passed on the code as it is.

## Not verified

- A real hang inside Core ML. None could be set off: the test build's hang waits before the model is called. How much
  memory, and whether a thread, a real one keeps is not known. If enough of them hold every thread that Swift's tasks run
  on, the limits do not fire either: dictation has a second limit on the main thread for that, meetings have not.
- That `MeetingRecorder` waits for the end of the recording after two runs that hung: read, compiled, not run.
- iOS suspending the app in the middle of a chunk. The Linux test stops its own process instead.
- The iPhone 18 Pro. It is not here.
