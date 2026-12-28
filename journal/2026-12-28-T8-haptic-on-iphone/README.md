# Haptic when a recording begins, checked on the test iPhone: iOS plays it, unmuted

## What I did

Task T8 checks the haptic that plays when a recording begins. F15 and F15a skipped it as "needs a hand on the
phone". This check needs no hand: the phone's system log shows what iOS did. No app code changed.

Setup:

- The test iPhone (iPhone 15 Pro), with the test app and its dictation keyboard installed.
- The real microphone, not the test input. The test input uses the .playback category, where muting while
  recording does not apply.
- Raw mode, with Safari in front and a text field focused.
- The system log was saved with `pymobiledevice3 syslog live` during 3 dictations. Each recording was thrown away
  with Discard.

The script is `haptic-test.sh`, beside this README. It is a --then file for `tools/device-test.sh`.

## Result

Final run, 00:23 to 00:25 on 2026-12-28:

- 3 recordings.
- 3 "played feedback" lines from the keyboard, 0.15 s, 0.22 s and 0.14 s after the app logged "session recording".
- iOS's audio service started the haptic output each time.
- No mute line.

An earlier run of the same code gave 3 of 3, at 0.14 to 0.22 s.

So iOS plays the haptic at each recording start, unmuted, once per recording.

## Control

To check that the log tells the two cases apart, a build was made without
`setAllowHapticsAndSystemSoundsDuringRecording(true)` in Microphone.swift. This edit was temporary and never
committed.

With that call missing, iOS logged `muteHaptics: [doMute: 1 why: 1] ... cached haptic mute state is muted`. It still
logged "played feedback" 3 times.

So "played feedback" alone proves nothing. The mute line is what tells the two apart. The call in Microphone.swift
is needed.

The script checks for both. Its checks pass on the good runs' logs and would fail on the control's.

## Failed on the way

- `tools/device-test.sh` on this branch stopped at "Keyboard last opened", below the first screen. main had since
  got the fix (F14). So a temporary copy of main's script was used, and then removed.
- The tested app is this branch's build, without F13 and F14. They did not change the haptic code.

## Process

The script was once edited with a python heredoc. The control edit in Microphone.swift was undone with
`git checkout` on that one file, not with the edit tool the runner asks for. The control edit was the only change
in that file.

## Left clean

The phone was left clean: the app, the keyboard and the model were removed. The room recordings were held in
memory only. The raw system logs are not committed, because they hold other apps' lines.

## Not verified

- How strong the haptic feels in a hand. The log shows iOS driving the haptic output unmuted, not the motor moving.
- The haptic with F13 and F14 merged in.
- The person's iPhone 18 Pro.
- With System Haptics turned off in iOS Settings.
- Bluetooth microphones.
