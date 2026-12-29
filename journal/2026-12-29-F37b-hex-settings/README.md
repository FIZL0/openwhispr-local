# Settings has the look of Hex's iPhone app, with every setting it had

Settings is built from Hex's own settings files (Hex, MIT, commit 609addc; its settings files are unchanged up to c9dc162),
on the building blocks F37a took over for the home screen. It is one page of cards, in dark and light.

## Pictures

- [dark.jpg](dark.jpg), [light.jpg](light.jpg): Settings from top to bottom, Keyboard and Models.
- [dark-pages.jpg](dark-pages.jpg), [light-pages.jpg](light-pages.jpg): the other pages.
- [largest-text.jpg](largest-text.jpg): the largest text size.
- [small-iphone.jpg](small-iphone.jpg), [small-iphone-light.jpg](small-iphone-light.jpg): an iPhone SE (375 pt); the last
  four pictures of the light one have the largest text.
- [test-button.jpg](test-button.jpg): the Test button against a small stand-in server: it works, a refused key, and the row
  with the server's name.
- [server-and-licenses.jpg](server-and-licenses.jpg): the Transcription server, Notices and the Apache License, on the
  iPhone 18 Pro above and the iPhone SE below, each in the largest text, dark and light.
- [iphone.jpg](iphone.jpg): the Test iPhone, with real states: before and after a change, Ribbon 1 downloading, paused, the
  delete question, Speaker labels downloaded, the menu, language search, the lower part, editing the prompt, the reset
  question, and after the reset.

All but iphone.jpg are from the Simulator (iPhone 18 Pro, iOS 27.2), taken with [simulator.sh](simulator.sh). [iphone.sh](iphone.sh)
is the run with real states on the Test iPhone.

## Every setting, before and after

None lost, none added.

| Setting | Before | Now |
|---|---|---|
| Keyboard (setup and state) | first section | first card |
| Models | first section | first card |
| Go through setup again | first section | last card |
| Full keyboard | own section | first card |
| Language, Mode Raw/Polished, Clean up while I talk | Dictation | Dictation (Mode is two buttons side by side, was a menu) |
| Stop listening after, Go back by itself | Dictation | Microphone |
| Word list | Cleanup | Dictation (the words count in Raw too) |
| Free memory after, Cleanup prompt (with Reset to default) | Cleanup | Cleanup |
| Cleanup server, Transcription server (address, API key, model, Test) | Your own servers | Your own servers |
| About (version, source code, not affiliated, Hex credit, privacy, notices, Apache licence) | last | last card |

On Models, everything is the same: Download, Pause, Resume, Use, Delete, progress, "In use", the notes per model for
Ribbon 1, the three cleanup models, Speaker labels, and the three Summary models.

## Decisions

- **One page of cards**, not Hex's separate Keyboard, Dictation and Privacy pages: it saves a tap, and our scripts still
  find the rows.
- The long texts under each section are now one or two lines in the row they belong to.
- A word is removed with an x beside it, as in Hex, in place of a swipe or Edit. There is no question first, as before.
- Ticks are black or white, not green, as on the Home screen.
- The text of Full keyboard says where Dictate is only while it is on, and no longer says that without it the keyboard is
  only for dictation.
- Corrected texts that had become untrue: the full keyboard has eight languages (it said English), and "It has no letter
  keys" is gone from the Full Access text.
- VoiceOver now hears card headers as headers and the chosen segment as chosen. That is two lines in
  Look/SettingsComponents.swift, outside Settings.
- With the largest text, values, fields and buttons go under their titles.

## Failed on the way

- With the largest text, Add squeezed the word field. Add is under the field now.
- The Simulator closed the app twice in long runs. A memory warning makes the app log its free memory, which traps in the
  Simulator (func memory() in DictationSession.swift, known from docs/device-testing.md). It is not from Settings. A
  follow-up task is filed for it: B12.
- With the largest text, Notices was blank on the iPhone 18 Pro: the whole file was one text, too tall for iOS to draw. It
  is drawn paragraph by paragraph now. The spec review had asked for pictures of that page.
- The first iPhone script tapped the row behind the reset question, not its button.

## Checks

- `tools/check.sh` passes. ServerTestTests has 6 tests, ModelDownloadTests 11.
- `tools/device-test.sh --then iphone.sh` passed on the Test iPhone with all but the last fix, of Notices: Clean up while I talk turned on and
  Raw picked, both kept after a restart; Stop listening after set to 10 minutes; German found by search and picked; prompt
  changed and reset; Ribbon 1's progress seen moving in two readings (for example 176.8 then 314.4 of 557.1 MB), paused,
  deleted; Speaker labels downloaded.
- In the Simulator: words added, one replaced by its other spelling, one removed; the Test button against the stand-in
  server.

The app and its data are off the Test iPhone again; the two temporary simulators are deleted.

## Not verified

- The light look and the largest text on the Test iPhone: Simulator only.
- The Use button and the "In use" tick with two cleanup models in the new look: the code is unchanged apart from style, and
  it was not looked at.
- The Test button of the transcription server in the new look: it is the same page as the cleanup server's.
- The fix of Notices on the Test iPhone: Simulator only.
- VoiceOver by ear.
- iOS 17 and 18, and the iPhone 18 Pro itself. It compiles for iOS 17.
