# F5: meeting recording in the background

Meeting mode now records with the phone locked, shows the time and an End button on the Lock Screen, and transcribes in
chunks while it records. After a timer took the microphone it goes on by itself, and a meeting that the app was killed
in is recovered and transcribed at the next launch.

![Ten minutes recorded with the phone locked](ten-minutes-locked.jpg)

![A killed meeting, recovered at the next launch](killed-and-recovered.jpg)

## What it does

- Records in the background into `audio.wav`.
- Transcribes in chunks of at most 15 seconds, cut in a pause. Each chunk is one line in `transcript.jsonl`, so the
  transcript can go on after a restart.
- Uses the server first when one is set, else Ribbon 1 on the phone.
- Keeps an `index.json` of the meetings. At the next launch, any meeting left open is recovered.
- Shows a Live Activity with the elapsed time and End.
- A plain Meetings screen: start, end, the list, the transcript, and delete.
- Code: `ios/Sources/App/Meetings` and `ios/Sources/LiveActivity`.

## Ported from upstream

From OpenWhispr commit 41454d8, listed in NOTICE:

- `MeetingRecordingWriter` and `WavHeader`.
- `CaptureHealthPolicy`.
- Capture after `LivePCMStreamingModule`.
- The recovery idea of `meetingRecovery.ts`.

## Checked on the test iPhone

iPhone 15 Pro. The test app was built with the test input option. The input was a generated 11-minute wav with three
voices from piper, played as the microphone.

- 639.9 s recorded with the phone locked. Ended with End on the Lock Screen. Transcribed 0.2 s after that.
- 50 chunks. 31 of 1853 words differ from the script (1.7 %). "forty thousand" and "40,000" count as equal.
- Memory 112 MB, and 713 MB while Ribbon 1 works.
- Killed 58.5 s into a meeting. At the next launch, the 58.5 s were recovered and transcribed. The Lock Screen said
  "Recording stopped. Open the app to keep it".
- A meeting without a speech model waits. It was transcribed after the model was downloaded.
- Real microphone, app in the background: a Clock timer took the microphone. The meeting went on by itself 0.3 s after
  the timer stopped, also after 47 s of ringing. After 171 s it went on as well.
- A dictation Session started and ended during a meeting. The meeting kept recording.
- All test recordings were deleted in the app ("deleted with its recording" in the log). The test app was removed from
  the phone at the end.
- `MeetingTests`: 33 tests, passing on Linux.
- The 10-minute run came before the fixes from the review (below). After them the short locked meeting, the kill, the
  timer and the deleting were run again on the phone, not the 10 minutes.

## Failed or changed on the way

- **Live Activity extension, first try**: started in its own main, it crashed at once in ExtensionFoundation
  (`_EXRunningExtension`). `Activity.request` had succeeded, but no Live Activity showed. The fix is to link with
  `-e _NSExtensionMain`. The crash report from the phone showed the cause.
- **Interruptions, first try**: the microphone was tried every second during an interruption, as upstream does. In the
  background the meeting never went on after a timer. Nine variants were measured in two runs. Only a mixing session
  that waits for iOS to end the interruption, and does not set the category again, worked. Upstream's non-mixing
  `.record` failed in the background too. An earlier run that seemed fine had reopened the app. The code is now in
  `InterruptionWait.swift`.
- **Lock Screen taps by name**: the screen went dark before the tap. Tapping by position at once worked.
- **Siri as the interruption**: Siri is not set up on the Test iPhone, so a Clock timer was used.
- **`device-test --wav` with an 11-minute wav**: its own check waits for the whole wav.

## Fixed after the review

- Recovery could delete a recording whose header was damaged or could not be written. Now it deletes one only when it
  is known to hold no sound.
- A change of microphone during an interruption tried for the microphone too early.
- A restart set the category again when dictation had changed it, which iOS refuses in the background. Now it takes
  any session that records and mixes.
- A paused Live Activity said "Recording stopped" after 2 minutes. Now it says "Recording paused", "Open the app to go
  on".
- Two chunks in a row that always fail held up the rest of the meeting. Now a second pass goes on past them.

## Choices

- The phone's own microphone is also used with a headset.
- Recording mixes with other apps' sound.
- Audio is kept until the person deletes the meeting. It is left out of backups.
- A dictation Session and a meeting share Ribbon 1.

## Not verified

- A real phone call as the interruption. The Test iPhone has no SIM service.
- Siri as the interruption.
- The iPhone 18 Pro. It is not here.
- A meeting of several hours.
- A transcription server from the phone. The Linux tests cover the choice of server and the 2-minute rest.
- Headsets.
- The Live Activity's 8-hour limit.
- What a paused Live Activity looks like after 2 minutes: the timer's banner covered it in the test.
- A change of microphone during an interruption, and a restart after dictation changed the session: only from the code.

## Follow-up and left on the phone

- **B1**: dictation may have the same problem with the microphone during an interruption. To reproduce it with the real
  microphone: `wda launch com.apple.mobiletimer`, set the wheels to 0 hours, 0 min, 8 sec, tap play, and wait until it
  rings. Stop it with `ui tap 1022 165`. Then look in `app-log.txt` for "goes on", without opening the app.
- The Clock app's timer wheel is left at 8 sec. It was 3 min before.
