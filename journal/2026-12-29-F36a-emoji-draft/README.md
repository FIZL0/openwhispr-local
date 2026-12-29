# F36a: a draft of emoji in the full keyboard, not in the app yet

Nothing the person sees has changed. The session ran long after swipe typing (F36b), so the emoji work goes on in a part
of its own. `FullKeyboardView+Emoji.swift.txt` is the draft: Hex's file, cut down for this keyboard. It has never been
compiled.

## What is left

1. Copy the draft to `ios/Sources/FullKeyboard/FullKeyboardView+Emoji.swift`.
2. In `FullKeyboardView.swift`:
   - Make `emoji = FullKeyboardEmoji(field: DocumentProxyTextTarget…)` before the engine, and give the engine
     `emoji.target` as its target.
   - Drop `private` from what the draft uses: `strip`, `callout`, `accentCallout`, `dictateKey`, `host`, `palette`,
     `isStripHidden`, `hidePopup`, `keyFeedback`, `selectionFeedback`, `refreshReturnKey`, `refreshStrip`.
   - `engine.onEmojiKey` calls `emojiKeyTapped()`; `emoji.target.onSearchReturn` calls `endEmojiSearch()`.
   - `engine.onEdit`: while searching, only `refreshEmojiSearch()`.
   - `strip.onSelectSuggestion`: `recordEmojiUse` for a suggestion of kind `.emoji`.
   - `refreshStrip` shows `withEmoji(engine.suggestions)`.
   - `applyAppearance` calls `paintEmoji`; `memoryWarning` calls `forgetEmojiLibrary`.
   - `appear` and `disappear` call `closeEmojiPanel`; `appear`, and `textDidChange` for a new field, call
     `refreshEmojiKey`. `textDidChange` does nothing to the keys while searching.
   - `setStripHidden(true)` closes the panel, so that a dictation's strip never lies over it.
   - The search needs room above the keys: add `emoji.searchLift` to `preferredHeight`, and in `layoutSubviews` move the
     plane, the pop-ups, the suggestions, Dictate and the globe down by what the view has of it so far, take it off
     `engine.availableHeight`, and call `layoutEmoji`. `engineChanged` compares the frames, so it needs the same shift.
   - The globe is hidden while the panel shows, but not while searching.
3. `ios/build.sh`, `hex_words`: `ios/HEXShared/FullKeyboard/Emoji/emoji-index-en.txt`.
4. `NOTICE`: the draft's source, the index (Unicode emoji-test.txt 18.0 and CLDR 49, and Hex's own chat words), and the
   whole Unicode License v3, which is `ios/HEXShared/FullKeyboard/Emoji/LICENSE-Unicode.txt` in Hex.
5. The spec, the READMEs and the glossary; then the check on the iPhone 15 Pro.
   `journal/2026-12-29-F36b-swipe-typing/iphone.sh` has the parts to reuse.

## Decisions in the draft

- Hex's experiments are left out: shortcodes such as `:pizza`, and ABC under the emoji key.
- The emoji key clears a message in the dictation strip, as typing does. During a dictation it does nothing.
- Hex's store of the emoji a person picks, with their skin tones, is used as it is. It is in the keyboard's own settings
  on the iPhone, and holds no words.

## Not verified

- Everything in the draft: it was not compiled or run.
