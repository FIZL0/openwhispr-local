# C2: the build for people no longer carries the test recording, and the server Test button no longer claims what it heard

The build for people (`ios/build.sh --unsigned`) carried `ribbon-sample.wav`, FluidAudio's test recording. The task
said only the device tests used it, but the Test button of the person's own transcription server also sent it. Both
are fixed here.

## What changed

- `ios/build.sh` copies `ribbon-sample.wav` only for `--device`. `NOTICE` says so.
- `ios/Sources/App/Settings/ServerTest.swift` and `ServerView.swift`: in the build for people, the Test button sends a
  second of silence (the existing fallback) and says "It took a second of silence as a test recording." It no longer
  says what the server heard, since servers can invent words on silence. It still checks the address, key and model.
- `ios/tests/ServerTestTests.swift`: a new test for that message.

## Decision

I did the task as written and did not keep the file in the build for people. Generating speech on the phone for the
button would be more code than this small task needs.

## Checked

- `tools/check.sh` passed.
- `tools/device-test.sh` passed on the iPhone 15 Pro.
- The unsigned IPA's file list (`unzip -Z1`) has no `.wav`.

- The Test button on the iPhone 15 Pro, against a stand-in server on this machine: it shows "Works, in 0.0 s. It took a
  second of silence as a test recording.", and the server got a 32723 byte request (one second of 16 kHz audio). For
  this, a test build was made with the `cp` of the recording commented out for the run only, so that it matched the
  build for people; `tools/device-test.sh --wav … --then …` drove the screens.
  - Port 8765 did not work: this machine's firewall blocks it, and the server got no request. Port 8472, already
    allowed, did.
  - The first tap answered "The Internet connection appears to be offline" while iOS asked about the local network; the
    second worked.

## Not verified

- Not tried with a real whisper.cpp or speaches server.
