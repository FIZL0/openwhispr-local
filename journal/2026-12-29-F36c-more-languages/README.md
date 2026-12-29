# F36c: seven more languages in the full keyboard

With the setting Full keyboard on, the keys now type German, Spanish, French, Italian, Norwegian, Polish and Portuguese
beside English: letters, long presses, autocorrect and suggestions. They follow the dictation language, and a slide on
the space bar switches both. Checked in Notes on the Test iPhone (iPhone 15 Pro) in German, Norwegian and English.

## The app grows

- 34 MB once installed: the seven languages' word lists are 31.9 MB, and emoji names in three languages 1.8 MB.
- 15 MB to download: the test build's IPA went from 15.2 to 30.2 MB.

## What changed

- `KeysLanguages.swift` picks the language, `FullKeyboardView+Languages.swift` gives it to Hex's keys.
- `patches/hex-one-language.patch` lets go of the lists of the language before at a switch.
- `NOTICE` has every list's credits, and PoliMorf's licence in full.

## Decisions

- The slide changes the dictation language too, so the two never disagree. With Auto-detect, or a dictation language
  without word lists here, it changes the keys only.
- A slide goes through the languages offered in the dictation keyboard and the iPhone's own. Our keyboard counts as an
  English one to iOS, so English is probably always among them.
- A slide can go to Norwegian, which Ribbon 1 does not know. That is the same as picking it in Settings: Ribbon 1 then
  gets no hint of the language.
- No autocorrect in two languages at once, as Hex has: it would map two languages' lists.
- German always uses its word list. In Hex that waits for an experiment's switch.
- Emoji names in German, Spanish and Norwegian came along: without them Hex's emoji panel does not open in those
  languages. The other languages search in English.
- Swipe typing works in English and Spanish only, as in Hex by default.

## Memory

The keyboard's limit is 177 MB. After each transcription, Ribbon 1 loaded (`memory.txt`): German 104 and 101 MB,
Norwegian 104 and 102 MB. English was 106 to 108 MB in F36a1.

## Checked

- Only the list in use is mapped. `MappedFiles.swift.txt`, in one test build only, asked the kernel every 4 s. In German
  only the `de` files, after a slide only the `en` ones, then `de` again, and in Norwegian only the `nb` ones. One file
  stays after English: `en.hxkg`, 608 bytes, for swipe typing.
- `iphone.sh`: "ich habe heute nciht viel zeit" became "Ich habe heute nicht viel Zeit", and "ikek" became "ikke". The
  slide to English and back, and the dictation language that follows. `states.png` shows it.
- The same check again on the final code, without the probe; it took the app off the iPhone again.
- `tests/KeysLanguagesTests.swift`, in `tools/check.sh`.

## Tried and failed

- The second run stopped at "the quick": the dictated text before it ended in a full stop, so the keyboard rightly wrote
  "The quick". The check now takes both. The third run, on the same build, passed.

## Not verified

- Typing in Spanish, French, Italian, Polish and Portuguese on the iPhone: no sentence was typed in them.
- Dictating in the languages: the takes were the English test recording.
- A slide with Auto-detect on, or during a dictation or an emoji search: Linux tests or reading only.
- Canadian and Swiss French: they get France's AZERTY.
- The spelling check of the app typed in, which is told the language.
- Landscape, other iPhone sizes, the light appearance, and the iPhone 18 Pro (not here).
