# Dictation keyboard: a Raw and a Polished dictation were inserted on the test iPhone

## What I did

Replaced the first keyboard with the dictation keyboard. Ran a Raw and a Polished dictation in Firefox's address bar
on the test iPhone (iPhone 15 Pro, iOS 27). The first tap opened the test app. The speech came from the bundled wav,
which is the test input, not a microphone.

The dictation runs used a scratch copy of main (with F2 and F4) plus this branch, and a throwaway model download.
This branch started before F2 landed.

## Result

- The app log shows the Raw text 0.55 s after stop (32 words).
- The app log shows the Polished text 0.99 s after stop (14 words).
- Keys typed. The language list and the Raw/Polished picker worked.
- "Download the speech model..." is shown when the model is missing.

Pictures:

- [Keyboard](1-keyboard.png)
- [Before dictating](2-before-dictate.png)
- [App opened](3-app-opened.png)
- [Back, recording](4-back-recording.png)
- [Transcribing](5-transcribing.png)
- [Raw inserted](6-raw-inserted.png)
- [Cleaning up](7-cleaning-up.png)
- [Polished inserted](8-polished-inserted.png)
- [The hint when the speech model is missing](9-error-hint.png)
- [The language list](10-languages.png)

## Merge note

main's `KeyboardViewController.swift` has F2's test keys. Take this branch's file whole. A line-by-line merge that
prefers this side still leaves the old keyboard code in, and does not compile.

`ios/README.md`: the bullet for the old keyboard is gone, replaced by "The dictation keyboard".

## What failed on the way

1. A normal iOS menu for languages was clipped to the keyboard's height, so one and a half rows showed. It is now our
   own list, and the keyboard grows to 290 pt.
2. iOS's scroll edge effect blurred the first row. It is turned off.
3. The default browser on the test iPhone is Firefox, not Safari.
4. The first dictation run had no models, because another task's clean-up had removed them.
5. A mistake in my edit of `tools/device-test.sh`: a comment swallowed the rest of a line.

## Review

The spec review found two faults, both fixed. A request whose app could not be opened was not taken back; now a stop
is sent. "No words to insert" could repeat on each new keyboard.

Kept, though not asked for by name: cancel while starting, the 2.4 s and 10 s limits, hold Delete to repeat, and the
server-only languages rule.

## Decisions

- `DictationRemote` holds no UIKit, so the Linux tests cover it (14 tests in `ios/tests/KeyboardTests.swift`).
- A running dictation is read from the app's `SessionState` on appear.
- Inserted IDs are shared by all keyboards, since iOS keeps one per app.
- Only the visible keyboard inserts.
- Nothing older than 30 s is inserted. It stays in Recent.
- Spacing follows upstream's rule, with `?`, `!`, `;` and `:` as closing marks.
- A live app that does not answer in 2.4 s is opened. It is given up after 10 s.
- A tap while starting takes the dictation back. Words already recorded are still inserted.
- The app icon opens the app without starting a session.
- The app icon is drawn in code, to leave the build alone.
- `ios/Bundle/Keyboard-Info.plist` is kept as is. The `ios/Resources` path in the task does not exist.
- `tools/device-test.sh` changed, because it typed with the old keyboard's key.

## Left on the phone

One or two example.com tabs in Firefox. The last run removed the app, the keyboard and the models.

## Not verified

- The Raw fallback hint after a real clean-up failure on the phone (the Linux tests cover it).
- The app being ended by iOS mid-dictation on the phone (the Linux tests cover it).
- The globe key inside the keyboard. This iPhone never asks for it; it needs an iPhone with a Home button.
- VoiceOver, checked by ear.
- Use without Full Access.
- Smaller iPhones and landscape.
- Notes, Messages and Safari (T5 does them).
- Real microphone speech.
- The simulator: it was busy, and the keyboard was seen on a real iPhone.
- The person's iPhone 18 Pro.
