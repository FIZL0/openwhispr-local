# T23: VoiceOver on the Test iPhone

VoiceOver was really switched on on the Test iPhone (iPhone 15 Pro, iOS 27) and driven with its own gestures by script. What it speaks was read from its Caption Panel. The app's screens and the dictation keyboard read well. Two problems were found and filed: B14 and F42.

## How it was driven

- VoiceOver was turned on with go-ios, `ios voiceover enable` (`ios15 voiceover enable` in the script).
- WebDriverAgent sends the flicks (next element) and the double taps (activate). VoiceOver takes both.
- Settings > Accessibility > VoiceOver > Caption Panel shows each phrase as it is spoken, the current word highlighted. The script takes screenshots about 3 per second and reads them with tesseract.
- `voiceover.sh` holds the steps. `heard.jpg` is one picture of the result.

## What it said

`heard.jpg`, left to right. Top row: "Starting…"; "Done, Listening…"; "Processing…"; the cursor on the dimmed Language picker. Second row: the inserted text being read; Undo with its hint; the full keyboard, where a touch on A leaves the cursor on iOS's microphone.

On the dictation keyboard, the keys were heard as: "Open OpenWhispr Local, Button", "Language: Auto-detect, Button", "Mode: Polished, Button", "Dictate, Button", Comma, Period, Question mark, Exclamation mark, Apostrophe, Quotation mark, Space, Delete, Return, then iOS's own globe and microphone.

- Double tap on Dictate: "Starting…", a short leftover "Dictate", then "Done, Listening…, Button".
- Double tap on Done: "Processing…", then the inserted text.
- The X while listening: "Discard, Button". A double tap on it ends the recording, and the cursor goes to Dictate.
- Mode tray: "Raw, Button", "selected, Polished, Button", "Close, Button".
- Language tray: the cursor lands on the last item, "More languages…".
- An error: "OpenWhispr Local was closed. Tap Dictate to start again." was spoken.
- Undo: "Undo, Button, Go back to the words as heard?"

In the app: Home; Settings (headings as "Heading", rows as "Keyboard, Ready, Button", "selected, Polished, Button", "Switch button"); Recent ("Copy, Dec 29, 2026 at 4:00 AM, Button", and "Copied" after a double tap); Meetings; the setup pages welcome, add the keyboard, keyboard on, almost ready, and download stopped; and all the swipe screen states: title, text, "Back to Messages, Button", "Stay in OpenWhispr Local, Button", "Continue in OpenWhispr Local, Button". So F24's fix of that screen holds on the real iPhone.

## Problems found

- B14, the full keyboard: the letter keys cannot be reached. Hex's `KeyboardKeyPlaneView` sets `isAccessibilityElement = false` and has no elements for its keys. Also the first suggestion "I" is read as a picture, "Logo Other, Night Sky".
- F42a, Undo: it is there for 10 s, and VoiceOver reads the text for about 5 s of that, but nothing says it is there. When it goes, the cursor jumps to the app behind. A double tap opened the Debug screen.
- F42b: after Done the cursor jumps to the dimmed Language picker.

## Cancel while processing

Not heard. With a short dictation the text came before the script reached the X. With a minute of speech, another run had cleared the models from the Test iPhone in the meantime, so no dictation started. VoiceOver then spoke that error: "Download the speech model in OpenWhispr Local first." F42b moves the cursor to Cancel, so its check hears it.

## State

VoiceOver and the Caption Panel are off again (seen in Settings).

The last run, without `--keep`, removed the app, its dictation keyboard and its data, and the lock is free.

## Failed on the way

- The phone's log hides the spoken text ("<private>"), so the Caption Panel is used.
- Several gestures sent in one WebDriverAgent call came out garbled ("D, Delta"). So each call sends one gesture, and waits for the screen to settle.
- Pausing the app (SIGSTOP) to stay in Processing froze WebDriverAgent with the app in front. In Safari the keyboard soon said the app was closed.
- The first run took the setup's try-it page for Home, because `wda launch` was used without `-testHome`.
- The first command was sent before the lock was held. It ran on after the lock was refused, and made three read-only queries (VoiceOver state, device info, accessibility settings) while another run had the phone.

## Not verified

- The name "Cancel" as spoken, and a double tap on it (above). `PARTS=cancel` in the script has not run to its end with the models there.
- `voiceover.sh` as one whole run. Its undo part ran as it is; the parts screens, keyboard and full were run step by step with the same functions before they were put together.
- The sound from the loudspeaker. No one listened and it was not recorded. The word highlight follows the speech, so the phrases were spoken.
- That a double tap on Undo brings back the raw words with VoiceOver on. The double tap from the script came at about the end of the 10 s.
- The Settings subpages (Models, Word list, servers, About), a meeting's page, and the setup's microphone page and end page.
- VoiceOver in other languages.
- The iPhone 18 Pro.
- Voice Control.
