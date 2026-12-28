# B1: the Session starts again by itself

## Result

Nothing was left to fix. The Session (F2) gets the microphone back by itself with the app in the background. F8 fixed
what B1 suspected, after B1 was filed. No app code changed. B1 was not reproduced: no check failed on main's code.

## What was tested

- Build: commit 45dc58a, main when this task began. `ios/Sources/App/Session` has not changed on main since.
- The Test iPhone (iPhone 15 Pro), real microphone. The app was in the background after Start session.
- The interruption was a Clock timer.
- `ios/build.sh --compile` passed.

## Results from the logs

Logs: `app-log-idle.txt` (2026-12-26) and `app-log-recording.txt` (2026-12-27).

| Round | Ring, from began to ended | Session ready after iOS said it ended | Next recording (keyboard, app not opened) |
|---|---|---|---|
| Idle, round 10 | 17.3 s | 0.16 s | recorded 18.1 s |
| Idle, round 60 | 67.4 s | 0.16 s | recorded 18.2 s |
| Idle, round 180 | 187.4 s | 0.14 s | recorded 18.3 s |
| In a recording | 29.0 s, after 25.1 s recorded | 0.17 s | recorded 18.4 s |

The fourth ring in `app-log-idle.txt` (07:19:42) does not count: it is run 6's failed recording round. The timer rang
before the recording had begun, and the script then tapped Dictate while it rang. With the Session off, that opens the
app, which got the microphone. So this one was not a restart in the background. Run 10 repeated the round properly.

Every recording ends in "error noSpeech". The peaks were 0.017 to 0.027 in a quiet room, so the speech gate said no
speech. These runs do not show text being delivered. F8 showed that with the test wav.

## Why the rings were long

F8 let the timer ring for about 10 s only. The app asks iOS for only a short extra background time, so the longer
rings (67 s and 187 s) were tested. iOS still woke the Session after 187 s.

## Why F2's check missed it

F2's check dictated a bundled wav with no interruption. With the test wav the app does not use the microphone at all,
so the check could not see this.

## Why InterruptionWait was not used

InterruptionWait exists because Meeting mode's watchdog tried every second. The Session has no such watchdog. It tries
only when iOS says "should resume", when the app is opened, or after an audio service restart. So it already waits
the way InterruptionWait would.

## Failed on the way

These are problems with the test script and setup, not the app.

- Raw no longer starts a recording. Dictate does.
- Clock's wheels stayed at 8 s, though the script set them to 59 s. So the script starts the recording first, then the timer.
- One script check read the log too late.
- `tools/device-test.sh` could not find "Keyboard last opened", which new rows pushed below the first screen. F13 has
  the fix on its branch. A temporary copy of its script was used, not committed.
- A microphone prompt left on the phone by an earlier run covered the app in runs 3 to 5. "Don't Allow" on it counted
  for the next install until the app was uninstalled.
- A WebDriverAgent left from a cut-off session no longer answered. `ui-15.sh up` does not restart one that is still
  running, so it was closed with `ios kill com.ryha.wda.xctrunner` under the lock.

The idle rounds are from run 6, which failed later, in the old recording round. The recording round is from run 10,
which passed. `timer-test.sh` as it is now was only run with `ROUNDS=recording`. Its idle rounds changed since run 6:
they no longer set the wheels.

## Command

    ROUNDS=recording tools/device-test.sh --then journal/2026-12-26-B1-interruption-restart/timer-test.sh

Without `ROUNDS`, all four rounds run.

## State of the phone

The last run removed the app, its keyboard and its data from the Test iPhone.

## Process

Two edits of `timer-test.sh` were made with shell commands (`sed -i`, a heredoc), not the edit tool.

## Not verified

- A real phone call and Siri. There is no SIM service, and Siri is off on the Test iPhone.
- An interruption that ends without "should resume". Then the Session waits until the app is opened, by design (see F8).
- A meeting recording at the same time as the Session during an interruption.
- The iPhone 18 Pro.
