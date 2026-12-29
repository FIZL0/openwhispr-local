# F38: the dictation keyboard records by itself, with the app closed

It works on the test iPhone (iPhone 15 Pro, iOS 27): the dictation keyboard records with the app closed, on iOS 26 and
later. It is off in builds for people until F39, which turns the recording into text. The switch is
`KeyboardDictation.canTranscribe`, which is false. Test builds turn it on with the launch argument `-testKeyboardRecords`.

Why it is off: a merge publishes a finished app to the person by itself. A keyboard that records but inserts no text
is worse than opening the app. Next is F39, which turns the take into text and switches it on for people.

## What changed

- `ios/Sources/Keyboard/KeyboardWebCapture.swift`: Hex's hidden web page, cut down to what the take needs.
- `ios/Sources/Keyboard/KeyboardTake.swift`: writes the wav and its note as the sound comes in, not at the end.
- `ios/Sources/Keyboard/KeyboardDictation.swift`: start, stop and the endings. No UIKit. 12 tests in
  `ios/tests/KeyboardDictationTests.swift`.
- Routing in `KeyboardViewController.swift`.

## Decisions

- A take is kept as a recording, so it shows in Recent and Try again works, whatever ends the keyboard.
- Hex's reopening of a lost microphone is left out. A lost microphone ends the take.
- The page is thrown away when the keyboard is hidden, so it cannot reopen the microphone after the return.
- The microphone is WebKit's default, not forced to the iPhone's own as in Hex.
- An audio context that is not 16 kHz hands the take over to the app.
- The limits are those of the app: 5 min maximum, 0.3 s minimum.
- The next keyboard says once, within 24 h, that a take stopped with the last keyboard.

## Checked on the test iPhone

App closed, in Notes, with the real microphone in a quiet room (peak about -30 dB, so real sound and not zeros).

- Take of 15.7 s, wav at 16 kHz mono. Notes stayed in front; the app was not running.
- Home pressed mid-take: 7.9 s. Still 7.9 s 10 s later and after coming back. The next keyboard said so.
- Switch to Safari mid-take: 7.9 s, the same after the return. (The spike's grew to 35.5 s.)
- Discard left no file. The next take worked.
- A Clock timer ringing mid-take: 16.6 s kept. The keyboard said the microphone was taken away. The next take worked.
- Without the microphone permission, the app opened and asked. In a live session the app answered and the keyboard
  recorded nothing. Without `-testKeyboardRecords` the app opened, as before.

Logs: `log-run3.txt` (Notes, Home, switch) and `log-run5.txt` (timer) are kept. On the final build `iphone.sh`, `app-records.sh`
and the timer part of `interruptions.sh` (`ONLY_TIMER=1`) passed: `log-final.txt`. `tools/check.sh` passed too.
Pictures: `notes-home-switch.png`, `timer.png`.

## Tried and failed, and what was learned

- `ios file ls` never ends when the folder is not in the App Group. The first run hung for 8 min. `helpers.sh` now has a
  timeout.
- Notes reopens an empty note without a keyboard, so the script taps into it.
- `log-run4.txt` says FAILED, "the take went on after the alarm". Clock offered 45 s instead of the 3 min the script
  counted on, so the timer had been ringing before the take began. A take begun while a timer already rings is not
  interrupted and records on. The script now counts on 45 s.
- A blank music bubble in the Dynamic Island in some pictures is Safari's own. It was there after opening Safari with no
  take.

## Review fixes

A microphone already lost when the page starts listening ends the take. The page is made again right after a lost
microphone. A wav whose note cannot be written is removed.

## Not verified

- A real phone call mid-take. No call could be placed here; the timer stands in for it.
- iOS 26, an iPhone 18 Pro, and phones with little memory. None were available. The version, permission and memory
  choices are covered by Linux tests; only the permission and live-session cases ran on the phone.
- A Bluetooth headset's microphone.
- A full disk mid-take, and a take reaching 5 min on the phone. The 5 min stop is a Linux test.
- Trying a kept take again from Recent on the phone. No speech model was downloaded. The format is covered by a Linux
  test that reads the wav back.
