# B6: the Processing spinner that never ended, on the person's iPhone 18 Pro

The person dictated in Notes, in Polished, with Auto-detect. The keyboard showed its Processing spinner, and it stayed for ever. The words "Processing for ever" are not on screen. The screenshot
shows the spinner without the line "Taking longer than usual…", which comes 3 s after Stop. So the screenshot was taken in
the first 3 s, or the keyboard's timer had stopped. It cannot be told which. The orange microphone dot was on, so the
app and its session were alive.

Nothing in the app ended the wait. A step that hangs in on-device speech had no limit, so the keyboard waited for it
for ever. It is not shown that this is what happened on the person's phone.

## Why F2's check missed it

F2 ran three good dictations (Raw, Polished, Polished) and looked at the times. None hung. No step of on-device speech
had a limit, so there was nothing to fail.

## Reproduced on main, before the fix

`HangTests.swift` (in this folder) uses the app's own limits, with a transcriber and a voice detector that never
return. It builds on the code before the fix. Build it from `ios/`, in place of `tests/SessionControllerTests.swift`:

    swiftc -parse-as-library -swift-version 5 Sources/Core/*.swift \
      Sources/App/Session/{SessionController,LiveChunks,DictationTimings,WarmMic,ModelResidency}.swift \
      tests/Harness.swift ../journal/2026-12-28-B6-endless-processing/HangTests.swift

On main, 3 checks fail:

    the app says transcribing after 121 s
    the keyboard is told: nothing
    [second dictation] the app says transcribing after 122 s

After the fix, it passes:

    the app says ready after 92 s
    the keyboard is told: Turning speech into text took too long.
    the app says ready after 1 s

The 92 s are 10 s for the voice detector, plus 81 s for a Ribbon 1 that is not loaded. With Ribbon 1 loaded, a short
dictation takes about 31 s.

## On the Test iPhone (iPhone 15 Pro, iOS 27), main's build

`iphone.sh` ran five Polished dictations in a row in Notes. The first came right after a fresh start of the app.
Text came 1.14 to 1.47 s after Stop. One dictation started while Ribbon 1's first load ran in the background. The load
took 12.41 s (10.74 s in front), and the text came 1.28 s after Stop. None hung.

So what set it off on the person's phone is not found. It is only shown that a hang in on-device speech gives exactly
this symptom, and that nothing on main ended it.

## Found by reading

Two more waits had no end:

- The last session's models were dropped with no time limit, and the next session waited for that.
- Dropping the cleanup model after a memory warning had no time limit either.

A lost message: when the error's notification got lost, the keyboard went to rest without a word. `KeyboardTests`
fails on main with `got [] want ["Took too long."]`. Fixed.

## The missing line in the picture

In a hang the keyboard does show "Taking longer than usual…" (seen 4 s after Stop on the Test iPhone). To see whether the
keyboard's timer can stop while it stays on screen, `touched.sh` disturbed it during a hang: the keyboard half dragged
away and back, and the iPhone locked and woken. Both times the line and then the error still came. A round with Control
Center says nothing: the script closed it with the Home button and so left Notes. So the picture was most likely taken
in the first 3 s, but that is not proven.

## Choices

- Limits for each step, in `SpeechLimits.swift`.
- A backstop on the main thread. A hung Core ML call can hold the threads that the timers need, so a timer alone is not
  enough.
- A kept recording, with Try again in Recent. This is needed for "can be tried again" to be true.
- The text of a retry goes to Recent and is not inserted.
- Recordings are kept for ordinary transcription failures too, not only for hangs.
- Kept recordings never expire, and they are not in iCloud backups.
- A silent reply from the person's server, followed by a failing Ribbon 1, still counts as no speech, as before.

## Spec review

Fixed:

- The raw transcript of "Clean up while I talk" was dropped when the whole recording then failed. It is now inserted.
- A transcript that arrived after the backstop could be inserted later. It no longer is.
- The recording was only in memory during the wait. It is now written to `Recordings/` after 4 s
  (`SessionController.saveAfter`), so it survives the app being closed.
- The same recording could be tried twice at once. It can no longer be.

## Failed on the way

Under heavy disk load (load average 24), the session tests took over 200 s. They were run with HOME and TMPDIR in
`/dev/shm`.

The existing test "a second call right after the session came back" could miss a moment of being off. It no longer
depends on seeing that moment.

## On the iPhone after the fix

On the Test iPhone (iPhone 15 Pro, iOS 27), this branch's build, run with `iphone.sh` and `EXTRA=hang.sh`, on 2026-12-28. The picture is `iphone.png` in this folder.

- Seven Polished dictations in Notes were all inserted. Text came 1.90 s after Stop for the first, right after a fresh start of the app. Four more in a row came 1.16 to 1.17 s after Stop. One started while Ribbon 1's first load ran, and came 1.19 s after Stop. The one after it came 1.28 s after Stop.
- With `-testSpeechHangs`: Stop at 12:52:55. Four seconds later the keyboard said "Taking longer than usual…". The error came 27.6 s after Stop: "Turning speech into text took too long. The recording is in Recent." The dictation after it was inserted 1.18 s after Stop. Nothing of the hung one was inserted.
- Recent listed the recording (0:14). Try again gave its text there, and the recording was gone.
- Two runs before that stopped because the rig's connection to WebDriverAgent dropped, before any dictation. The third passed, clean-up included.

## Not verified

- The person's iPhone 18 Pro, and what made it hang there.
- A real hang inside Core ML. On the iPhone it is simulated with `-testSpeechHangs` (test builds only).
- Real microphone speech.
- Control Center opened over the keyboard during a hang.
- The backstop on a phone.
