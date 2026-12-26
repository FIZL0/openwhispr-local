# F8: the session starts again by itself

The session (F2) now starts again by itself after an interruption: a call, Siri, a ringing timer, or a restart of iOS's
audio service. F2 had already built the rest: `.playAndRecord` with `.default`, five tries to switch the audio session
on, finishing the recording on an interruption, the engine that runs the whole session, idle time, the heartbeat, and
the 5-minute limit. Code: `ios/Sources/App/Session/`, with the new `WarmMic.swift`. How it is built: `ios/README.md`.

## How it works

`WarmMic.swift` holds where the microphone is: here, away, or back. When iOS takes it, the running recording is
transcribed and delivered, and the session goes off. So if the dictation keyboard is tapped meanwhile, it opens the
app. The app keeps listening. When iOS says the interruption has ended and the app should resume, or the app is opened,
or right after an audio service restart, the session starts again: up to 3 tries, 1 s apart. If iOS refuses, no error
is shown.

## Choices

- **The app does not switch its audio session off while the microphone is away.** iOS is reported to tell only a session that is still
  wanted that the interruption is over. This was not tested the other way.
- **Without iOS's "should resume", the session waits until the app is opened.** Another app may still have the
  microphone. This is the same rule as upstream.
- **The rest of the idle time still counts.** An interruption longer than that leaves the session off, so the
  microphone never comes on long after the last dictation.
- **The speech model is dropped meanwhile.** It loads again in 0.13-0.19 s.
- **End session during an interrupted recording also cancels the restart.**
- **The session shows as off meanwhile**, not as a new state, so the dictation keyboard needs no change.

## Checked on the test iPhone

The test iPhone (iPhone 15 Pro), iOS 27.0.1, 2026-12-26. The real app in the background, Safari in front, Raw mode.

- Two dictations of the test wav, the second started 2 min 9 s after the first one's text, same session, app not opened
  between: text 0.56 s and 0.31 s after stop, 32 words each. Log: `app-log-two-dictations.txt`. The same log has a take
  from the real microphone: 12.6 s, peak 0.017 (a quiet room), not empty. The speech gate said no speech.
- A Clock timer ringing 70 s while the session was idle, real microphone: session off at once, ready again 0.3 s after
  the timer was stopped. No log is kept in the journal for this one.
- A Clock timer ringing during a recording of the test wav: the 10.1 s recorded so far gave 15 words, inserted 0.54 s
  later while the timer still rang. Session ready 0.2 s after the timer was stopped. The next dictation worked without
  opening the app. The same with the real microphone: 11.6 s, then 24.4 s recorded after it. Log:
  `app-log-interruptions.txt`. Picture: `ringing-stopped-after.png` (ringing, stopped, after the next dictation).
  Script: `interruption-test.sh`, a `--then` file for `tools/device-test.sh`.
- Recordings are only held in memory, never written to a file. The last run removed the app, its keyboard and its data
  from the test iPhone.

## Changed after the review

- Opening the app during an interruption, and being refused the microphone, switched the audio session off. iOS might
  then never have said that the interruption was over. Now the audio session is left alone.
- A session the person had already ended, whose last text was still on the way, started again after a call. Now it stays
  off.
- A second interruption within a second of a restart could leave the session off. The loop of tries now stops at the
  first success.
- Run again on the test iPhone with these changes, real microphone: a timer in a recording (9.2 s recorded, session ready
  0.2 s after the timer was stopped, then 26.3 s recorded without opening the app), and the app opened while a timer
  rang (iOS gave the microphone at once, and the session stayed on after the timer was stopped). This run also removed the
  app and its data.

## Failed on the way

- One run failed because Clock offered another length than 3 minutes: another run had used an 8-second timer. The timer
  rang before the session began.

- Siri through WebDriverAgent (`/wda/siri/activate`) only showed "Turn On Siri", as Siri is off on the test iPhone. It
  was left off, and a Clock timer was used instead.
- WebDriverAgent does not always list Clock's Start button, nor ever the ringing timer's banner. So both are tapped by
  position.
- One run looked like a failure to restart, but the script had tapped the keyboard's Stop, not the timer's X.

## Linux tests

SessionControllerTests has 8 tests about interruptions (7 new, 1 changed). `ios/check.sh` passes, with the iOS compile.

## Not verified

- A real phone call and Siri. There is no second phone or SIM service, and Siri is off.
- The microphone refused while an interruption lasts, as in a call. The timer never refused it. The Linux tests cover the
  session's part, not iOS's.
- An interruption that ends without "should resume".
- A restart of the audio service.
- Speech (not just a quiet room) into the real microphone.
- Headphones coming or going.
- The person's iPhone 18 Pro.
