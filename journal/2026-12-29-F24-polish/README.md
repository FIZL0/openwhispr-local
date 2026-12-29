# Polish pass over the whole app and the dictation keyboard

What was done: a look-and-usability pass over the whole app and the dictation keyboard. How it ended: fixed. The table
lists the problems, worst first, and what was done about each. The last sections say what was left as it is, and why.

## Files

- [simulator.sh](simulator.sh): pictures and the accessibility audit of every screen. It has a new launch argument,
  `-testTrip`, in Test app builds only, which shows the swipe screen's states.
- [iphone.sh](iphone.sh): the `--then` file for `tools/device-test.sh`.
- [before-after-light.jpg](before-after-light.jpg), [before-after-dark-small.jpg](before-after-dark-small.jpg),
  [before-after-largest-text.jpg](before-after-largest-text.jpg): the top half is before, below it is after.
- [simulator-keyboard.sh](simulator-keyboard.sh): adds the dictation keyboard in the Simulator and takes its pictures.
- [keyboard-small-and-large.jpg](keyboard-small-and-large.jpg): the keyboard after the changes, on an iPhone SE (upper
  two rows) and an iPhone 18 Pro, in light, dark and with the largest text.
- [keyboard-on-iphone.jpg](keyboard-on-iphone.jpg): the first two pictures are More languages before; the rest are after.

## Problems

| Problem | What was done |
|---|---|
| 1 Swipe screen (SwipeBackView): VoiceOver could reach only its last button, neither the text nor "Back to Messages" | Now a container. The audit's snapshot lists the heading, the text and both buttons. VoiceOver's escape gesture closes it, and VoiceOver is told when the screen changes. |
| 2 Same screen, largest text: instructions cut off ("Swipe right along the bot…") | The text scrolls. With accessibility text sizes, the buttons scroll with it. |
| 3 Same screen: old blue system look, "Stay in OpenWhispr Local" 20 pt high, no main action on failure | The look of the setup, one filled button, 44 pt high. After a failure the button says "Continue in OpenWhispr Local", as there is nothing to go back to. On an iPhone with a Home button, where no swipe along the edge exists, the text points to the app's name at the top left. |
| 4 Home, first run: Continue setup looked like the three rows it covers | It is the one filled button. |
| 5 Home, a dictation that did not start looked the same as the resting state | The title "Dictation did not start" and a red mark. |
| 6 Home when Ready: slashed microphone read as a fault. The note "Your first dictation opens this app to turn it on" is not true where the keyboard records itself | A plain microphone, and "It turns on when you dictate." The same claim is removed from Settings > Go back by itself. |
| 7 Four text fields with no VoiceOver label (setup try-it, Keyboard page, meeting title, cleanup prompt) | Labels added. |
| 8 Tap areas under 44 pt: server fields, new word, Keyboard page field, meeting title, setup field, Raw/Polished in Settings | The whole row or box opens the field. Raw/Polished reach 7 pt further up and down. They reached into each other at first; the review found that, and taps at the edges now pick the right one. |
| 9 Setup with the largest text: Set up later and the download indicator took about a third of an iPhone SE | They stop growing at the first accessibility size, as iOS's own navigation controls do. |
| 10 Placeholders in light grey, too faint to read | The app's muted text colour. New words keep them from looking like filled-in values: "Like http://desk:1234", "Its name". |
| 11 Test on a server page is dimmed with no reason | "Fill in the address to test it." |
| 12 Recent: every Copy, Delete and Try again had the same VoiceOver name, and Copied was silent | The name has the date. Copied is announced. Voice Control still takes the short names. |
| 13 Keyboard, More languages: rows cut hard at the bottom | The rows fade. Gaps between the names take taps too. For the way back, Voice Control takes what the button says, "More languages", as well as "Back". |
| 14 Keyboard: a long message was gone after 4 s | It stays 4 to 8 s, by its length. Unit tested. |
| 15 Debug: old look, blue buttons, an empty box | The app's look, "Nothing yet.", and Copied is shown. |
| 16 Increase Contrast did nothing | Stronger muted text and dividers. |
| 17 Wording: "Added" on the keyboard, while not finished | Now "Not finished". |
| 17 Wording: a cut-off meeting's "recovered" | Now "cut off". |
| 17 Wording: About's credits did not name all the app's screens | They name all of them. |
| 17 Wording: on an iPhone SE, "Microphone on" | Now "Mic on" on the Home screen's top line, so it stays on one line. |
| 18 The setup's end picture in test builds showed "Set up later" where the real app shows "Close" | The Test app now shows "Close", as the real app does. |

## Left as is, with reasons

- Share and More on a meeting's page measure 39x36. They are iOS's own buttons at the top of the page.
- Language and mode on the keyboard look the same while a dictation runs, though they cannot be used then. This was
  decided earlier and is written in the code. VoiceOver says they are dimmed.
- Keys and chips on the keyboard are under 44 pt, like the system keyboard's.
- Setup try-it with the largest text opens scrolled to the field, with steps 1 and 2 above it. iOS keeps the focused
  field visible.
- "Download the speech model in OpenWhispr Local first." also shows inside the app. The keyboard shares the sentence.
- A meeting whose summary failed says so on its page, not in the list.
- Reset to default is dimmed until the prompt is changed. The note above it says so.

## False alarms

- The audit reported two switches in Settings as unreachable on the iPhone SE. The snapshot lists both, with labels.
- Contrast errors at the bottom edge are iOS's own fade. Those on setup try-it were taken during its fade-in. A second
  audit found none.

## Failed on the way

- The first Simulator pictures were of an old build. The build had not finished.
- Some pictures were taken in the middle of a transition. They were retaken.

## Guides

Read for reference only. Nothing was installed, run or copied from them: wshobson/agents "mobile-ios-design",
ehmo/platform-design-skills "ios" (Apple's Human Interface Guidelines as rules), and dpearson2699/swift-ios-skills
"ios-accessibility".

## Checks

- `tools/check.sh` passed. It runs again when the task is done.
- Simulator: an iPhone 18 Pro in light and an iPhone SE in dark, and both with the largest text (18 Pro in dark, SE in
  light). The accessibility audit ran at normal text size. After the changes also the 18 Pro in dark and the SE in light.
- The keyboard in the Simulator, after the changes: at rest, mode, language and More languages, on both sizes, in light,
  dark and with the largest text. Its text does not grow, like the system keyboard's.
- Test iPhone (iPhone 15 Pro) with `tools/device-test.sh`: every Strip state, the full keyboard, no Full Access, light
  and dark, and a dictation from Notes that opens the app and goes back.
- `tools/device-test.sh` passed before and after the changes.
- Reduce Motion on (18 Pro with the largest text, and the last pictures): the swipe hand stands still.
- Increase Contrast on: two screens were looked at.

## Not verified

- VoiceOver and Voice Control were not used by hand or spoken. Only the elements and labels they read were checked, in
  the Simulator.
- The last two changes to the swipe screen (the container, and buttons that scroll with the largest text) and the server
  placeholders were seen in the Simulator only, not on the Test iPhone.
- The Live Activity was not looked at and not changed. It did not show in the Simulator.
- The largest text on an iPhone SE: the server pages, About and Notices were not reached by the script.
- A dictation on the keyboard on a small iPhone or an iPhone 18 Pro: the Simulator has no models. It was seen on the Test
  iPhone.
- The keyboard on a small iPhone before the changes: no pictures. The longer message time has a unit test, no picture.
- Not run on a real iPhone 18 Pro.
