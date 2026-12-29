# F36a1: emoji in the full keyboard

With the setting Full keyboard on, the letters have an emoji key. Its Emoji panel, its Emoji search and the suggestions
put emoji in the text. Checked on the Test iPhone (iPhone 15 Pro) in Notes; tapping, swiping and dictating still work.

## What changed

- `FullKeyboardView+Emoji.swift` is the draft of F36a (`journal/2026-12-29-F36a-emoji-draft`), wired into
  `FullKeyboardView.swift` as its README listed. It compiled at the first try.
- `emoji-index-en.txt` (360 KB) is bundled, through `hex_words` in `ios/build.sh`. The test build's IPA went from 15.07
  to 15.23 MB. `NOTICE` credits it and has the whole Unicode License v3.
- The spec, the READMEs and the glossary (Emoji panel, Emoji search) say so.

## Changes against the draft

- The suggestions with emoji are remembered until the words or the text change, as Hex does, since the keys ask at
  every touch.
- The Emoji panel keeps one height while the search's room comes and goes. In the first run its grid stood about 13 pt
  too far left after a search, with the first column cut off: a taller panel passing by made the grid lay out anew.
- Review fixes: in a field that takes no emoji (email, web address) an open panel closes, and the emoji key is looked at
  again after a search. The search's room follows the strip height when the iPhone is turned. An emoji picked from the
  suggestions is counted also after a memory warning. The spec says up to three emoji for a finished word, as in Hex,
  and one for the word being typed.

## Decisions

- No switch of its own, as with swipe typing. The emoji picked are counted in the keyboard's own settings: emoji only,
  no words.

## Memory

The keyboard's limit is 177 MB. Read from the keyboard's own log after each transcription, Ribbon 1 loaded. Three runs, the last
on the final code (`memory.txt`):

- First run: before emoji 108 and 106 MB; after the panel, the search and picks 107 and 107 MB.
- Second run: before 109 and 106 MB; after 107 and 107 MB.
- Last run: before 108 and 106 MB; after 107 and 107 MB.

## Checked

- `iphone.sh`: the suggestion "pizza " offers a pizza emoji and tapping it types it; the panel, a grinning face; the
  search "dragon", a dragon emoji. Then "teh quick" corrected, and "hello" and "keyboard" swiped, two takes.
- `look.sh`: the panel, the search and back, twice, in dark and light; the grid's emoji stay in place. The look was put
  back to dark.
- `fields.sh`: from Company to an email address in Contacts, with the keyboard up. The open panel gives way to the
  letters, without an emoji key; an open search stays until it is closed, as in Hex, and then the letters come too.
- `states.png` and `looks.png`. `tools/check.sh` passed on the final code, and `tools/device-test.sh`
  took the app off the iPhone again.

## Tried and failed

- The grid shift above.
- The first version of `look.sh` compared an emoji of the suggestion row, not of the grid, so it could not have seen the
  shift. It was corrected.
- `fields.sh` took four runs. The email row lay under the keyboard; Contacts kept the draft of that run, which the check
  now discards (Contacts has no contact and no draft left); and scrolling puts the keyboard away, so Company and Email
  had to be on the screen together.

## Follow-up

- B11: the full keyboard when the iPhone is turned while it is up.

## Not verified

- The iPhone turned, in the panel or the search (B11).
- Skin tones (a long press on an emoji).
- The emoji counted after a memory warning: read in the code only.
- VoiceOver in the panel.
- Other iPhone sizes and the iPhone 18 Pro (no such device here).
- Opening the panel while a message is in the Dictation strip, and during a dictation: read in the code only.
