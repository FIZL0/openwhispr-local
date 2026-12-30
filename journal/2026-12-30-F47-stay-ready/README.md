# F47: Stay ready for

Result: after one trip for Text Edit, the app stays ready for a time the person picks ("Stay ready for": Off,
15 minutes, 1 hour by default, or 8 hours). It cleans later takes in the background. It works on the Test iPhone.

The design is in `ios/README.md` ("Stay ready for"). It is not repeated here.

## Files

- `iphone.sh`: the check on the Test iPhone.
- `app-log.txt`: the app's log of runs 2 and 3.
- `states.jpg`: the Settings row; the note after the real recording; the take after it.

## Measured

Test iPhone, iOS 27, on USB power.

- Run 2, 1 hour (default) picked: the trip opened the app (cleanup 18.1 s, the first after install). The next take
  stayed in Notes, 6.4 s. A real recording by the keyboard interrupted the silence for 47.6 s. The silence played
  again 0.1 s after iOS said the interruption was over. The next take stayed in Notes, 6.0 s. Same app process
  throughout.
- Run 3, 8 hours picked: locked for 65 minutes, same process (32660). The take after it stayed in Notes, 6.4 s.
- Then 15 minutes picked: the wait ended by itself 15 min 1 s after the cleanup. The next take opened the app
  again and was cleaned.

## Decisions

- Each cleanup starts the time anew, as R5b's model of a day counted it.
- The session counts as off meanwhile, so the keyboard records by itself.
- The keyboard is told a time, not a sign of life, as iOS can pause the app during a long recording.
- An app that gives no answer in 2.4 s is opened, as for a session. The raw text comes after 10 s, since a
  cleaned text is what the person picked.
- The silence is not tried again during an interruption, as that could disturb the keyboard's recording. If iOS
  never says the interruption is over, the next take may wait 2.4 s and open the app once.
- The row shows only with "Open the app".
- A meeting or a session ends the waiting.
- Added for the check: two test-build notifications that switch the keyboard between its microphone and the
  sample (`docs/device-testing.md`). Opening the app again would have ended the wait.

## Failed on the way

- Run 1 lost the connection to the test driver (RemoteDisconnected) before any take.

## Checks

- `tools/check.sh` passed.
- `iphone.sh` parts takes, hour and expiry passed.
- Spec review: no code fault. The expiry check was made strict.

## Not verified

- The default 1 hour running out on the iPhone. 15 minutes ran out, and 65 minutes passed with 8 hours picked.
- 8 hours in full.
- A phone call, Siri or another app's audio during the wait.
- Low memory.
- Speech into the real microphone. The room was quiet, so that recording gave no text itself.
- An app that iOS ended while the keyboard counts on it (Linux tests only).
- Closing it in the app switcher.
- Without USB power, and battery over a day.
- The iPhone 18 Pro.
- iOS 26.
