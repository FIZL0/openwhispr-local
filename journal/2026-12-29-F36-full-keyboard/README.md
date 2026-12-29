# F36: the full keyboard types and dictates, behind a setting that is off

With the setting Full keyboard on, the dictation keyboard has Hex's letter keys, autocorrect and suggestions (English).
Its Dictate key drives our dictation, and the dictation strip shows the take. With the setting off, the keyboard is as
before. Checked on the Test iPhone (iPhone 15 Pro): typing and dictating in Notes and Safari, with the setting off and on.

## What changed

- The setting is in Settings, above Dictation. It is off by default.
- Hex's files are fetched at a pinned commit, listed in `hex-files.txt`. Two patches are applied, and the result is
  compiled into `FullKeyboard.framework`.
- The framework is opened with `dlopen` only when the setting is on. With it off, no framework is loaded.
- The dictation strip is our own SwiftUI row over Hex's suggestions.
- `NOTICE`, the spec, the README and the glossary say what the full keyboard is made of.

## Decisions

- A framework, not a second keyboard. Off then means not loaded.
- A pinned download, not copying about 27,000 lines into the repo.
- A word kept over autocorrect is remembered in memory only. It is never stored, and no log line holds typed text.
- Emoji, swipe typing, more languages and key clicks are left out, because the brief asks to split them. They are
  F36a, F36b, F36c and F36d.
- If the setting is turned off while the keyboard's process still runs, the dictate bar comes back at once. The loaded
  code stays until iOS ends that process.

## Memory

The limit for the keyboard is 177 MB.

Measured first, with a scratch build of all of Hex's keyboard (4.1 MB framework):

- Bar: 16.4 MB on screen, 53.9 MB with Ribbon 1 loaded, 91 to 102 MB while recording (peak 102.5), 66 MB between takes.
- Hex's full keyboard: 13.6 MB on screen, 51 to 55 MB with Ribbon 1 loaded, 52 MB after typing (peak 59), 62.6 MB
  after one take and with the emoji panel's key tapped (peak 66). This was with Hex's own recording bar.
- So the letters cost about 4 MB.
- Most of the jump while recording in the bar is probably the Metal dots. This is inferred: it comes when recording
  starts, and it was not measured separately.
- Only one real take ran on the full keyboard in that probe. The script's Done tap hit Notes' own Done button.

The real build (framework 2.5 MB, word lists 3.9 MB) was measured with `memory.txt`, which the keyboard logs right
after each transcription. Three takes of 14.6 to 16.2 s in Notes and one in Safari, all Raw.

- Setting off: Ribbon 1 loaded at 51 MB. Then 99, 97 and 97 MB in Notes, and 109 MB in Safari. No framework was
  loaded, as the log shows.
- An earlier run with the setting off: 57 MB loaded, then 106, 104, 103 and 110 MB.
- Setting on: the framework loaded in 17 ms at 7 MB. Ribbon 1 loaded at 55 MB. Then 103, 102 and 102 MB in Notes, and
  101 MB in Safari.
- The highest reading seen was 110 MB with the setting off, 67 MB under the limit.

## Checked on the Test iPhone

- `iphone.sh` is the check. It makes sure our keyboard is on screen, not iOS's own keyboard.
- `keys.sh` is also in the folder. `memory.txt` is the memory log.
- `states.png` shows the keyboard at rest, with suggestions, while recording, and with the language and mode.
- `safari-and-setting.png` shows a typed and a dictated text in Safari, the setting, and the setting off again.

## Tried and failed, and what was learned

- Probe runs 1 and 2 failed. The scratch copy had no git repo and no `helpers.sh`.
- Device run 1: WebDriverAgent died.
- Device run 2: the full keyboard ended at once, and iOS put its own keyboard there. The crash report showed that iOS
  calls the completion of `requestSupplementaryLexicon` on its own thread. Swift 6 took the closure for main-thread
  code. It is fixed with `@Sendable`. The check now makes sure our keyboard is on screen.
- Device run 3 passed. There were no new crash reports.

## Review fixes

The spec review found these, and they are fixed:

- Kept words were stored. They are not stored now.
- Messages in Hex's compiled strip named Hex.
- The word lists were not in the cache key.
- Some comments were stale.
- Safari was not asserted by the check.

## Not verified

- Other iPhone sizes, the iPhone 18 Pro, landscape, the iPhone Duo and iPad. The layout code is Hex's, and it was
  not looked at here.
- The light appearance.
- VoiceOver on the letter keys.
- More languages in the dictation strip.
- Hold-to-talk on the Dictate key.
- Polished and Undo with the full keyboard.
- A long take with the full keyboard on.
