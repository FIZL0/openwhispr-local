# Going back to the app after the keyboard opened ours

## Result

On the test iPhone (iPhone 15 Pro, iOS 27), a dictation started in Messages (an unsent draft) and one in Notes each
ended up back in the same app by itself, 0.6 s to 0.7 s after the session was recording. The text was inserted there.

Picture: [Messages and Notes](messages-and-notes.jpg). Script: [iphone.sh](iphone.sh), a `--then` file for
`tools/device-test.sh`.

## What was built

- `ReturnToHost`, `HostAppCatalog` (in `ReturnTarget.swift`), `HostAppObserver`, and `SwipeBackView`.
- The setting "Go back by itself", on by default.
- In the keyboard: `HostFinder`, `HostMemory`, and `HostArbiter.c`.
- The link `openwhisprlocal://dictate?from=<bundle ID>`.

## What was found

- The way the task named (UIKit's `_UIRemoteKeyboards`, read in the app) does not work on iOS 27. In 5 tries the
  value was empty, our own app, or the Home Screen (`com.apple.springboard`). It never was the host app. It is kept as
  the second way, for iOS versions where it works. Upstream saw it work on 26.4.
- `UIApplication._systemNavigationAction` (the "◀ Messages" link) exists, but it is nil.
- So the keyboard finds the app itself, the way Dictus (MIT) does: `_UIKeyboardArbiterClient`, switched on while the
  keyboard is loaded. This replaces one private method, inside the keyboard's own process. A name is only believed when
  its process ID is the one the keyboard's controller has.
- Going straight from our app to Notes, with the text field still open, this failed 3 of 3 times. The arbiter's record
  was empty. From the Home Screen or a freshly started app it worked 6 of 6 times.
- Registering again with the arbiter did not help.
- `HostMemory` fixes the case where a keyboard has seen that app before. This was seen to work, with the "Back to Notes"
  button. The first time in such an app, the Swipe screen shows.
- Links: `ichat://` for Messages, not upstream's `sms://`, which starts a new message. WhatsApp, Slack and ChatGPT
  as Dictus measured them. Safari has none, on purpose.
- Only Messages and Notes were tried here.
- `tools/device-test.sh` had stopped working, because the first screen got longer. It now scrolls to "Keyboard last
  opened", and taps away a leftover microphone question.

## Also seen

- "Dictation did not start", with the reason, when the speech model is missing.
- A start with the app not running and the real microphone also went back.
- The Swipe screen with the setting off, and after a dictation from Safari. Its "Back to Notes" button and the link in
  the status bar ("◀ Notes") both went back.
- No screen over the app's own text field.

## Review

The first spec review found nothing missing. It noted that the Dictus way was not in the task. It was kept, because without it
the task's check fails on iOS 27. The second one noted that the first return to an app can still show the Swipe screen
(see above), and that the keyboard looks up and remembers the app also with the setting off. That was kept: the
"Back to …" button on the Swipe screen needs it, and the names stay in the App Group on the iPhone.

## Decisions

- The host's bundle ID travels in the link. So another app or a web page could name an app to go back to. It can only be
  one from the catalog, and only its fixed link opens.
- No screen shows when the keyboard is used in our own app.

## Not verified

- The swipe along the bottom edge that the Swipe screen asks for. WebDriverAgent's swipes (5 different ones) did not
  reach iOS's own gesture. Real touch input (`pymobiledevice3 … universal-hid-service drag`) needs a newer disk image
  than the test iPhone has mounted ("does not include it: … from 27A5194q on"). It was not replaced, because other
  tasks were using the phone.
- iOS 17 to 26.
- The person's iPhone 18 Pro.
- Every app in the catalog other than Messages and Notes. Mail comes with iOS but was not tried; the others need an
  install and mostly an account.
- An iPhone with a Home button. There the bottom-edge swipe does not exist.
- VoiceOver, checked by ear.
- Light mode and large text on the Swipe screen. F24 looks at every screen.

## Runs

- The last full run of `iphone.sh` passed on December 27, 2026, without `--keep`, so the app, the keyboard and their
  data are off the iPhone. After it the script changed: the swipes that did nothing are gone, and it deletes all of its
  own notes. The changed script was not run as a whole; its delete loop was, in a run of its own.
- Four notes and one draft from the runs were deleted. iOS keeps the notes in Recently Deleted for up to 30 days.
- One run stopped before the new code began, because the keyboard did not open in the test field. The next run passed
  that step. The cause is not known.
- `tools/check.sh` passed.
