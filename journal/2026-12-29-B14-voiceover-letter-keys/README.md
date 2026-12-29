# B14: VoiceOver reaches the full keyboard's keys

VoiceOver was really switched on on the Test iPhone (iPhone 15 Pro, iOS 27) and driven with its own gestures. What it spoke was read from its Caption Panel. The full keyboard's letter keys can now be reached and typed with VoiceOver.

## How it was driven

- VoiceOver was on, and the Caption Panel was on (Settings > Accessibility > VoiceOver > Caption Panel).
- `keys.sh` holds the steps. It checks that the Caption Panel switch is on.
- `heard-before.txt` and `heard-after.txt` hold what was heard.
- `numbers.jpg` shows the cursor on the 1 key.

## Reproduced

On main's code, before the fix, the check FAILED. The walk went "The, Button", "I'm, Button", "Dictate, Button". No letter key was ever read. Touches on A, B and L read no letter. The first suggestion was read "Night Sky".

## Cause

Hex's `KeyboardKeyPlaneView` draws all the keys and has no elements. The first suggestion's label already was "I". VoiceOver describes a button with a one-letter label as a picture.

## Fix

- `KeyElements.swift`: one element per key, on the plane, from our side. Hex's file is unchanged. A double tap presses the key through Hex's own began and ended.
- `KeyNames.swift`: marks are spoken in words. The first suggestion is "I, suggestion".
- `ios/patches/hex-suggestion-names.patch`: a one-line patch.
- `FullKeyboardView.accessibilityElements` sets the order.
- After the emoji key, the cursor goes to the panel. After 123, #+= or ABC, the cursor goes to the key in the same place.

## After

The final build walk went: I suggestion, The, I'm, Dictate, Q to P, A to L, Shift, Z to M, Delete, Numbers, Emoji, Space, Return, then iOS's globe and microphone.

Double taps typed A, b, shift+L, space, 1, delete and comma. Return closed the single-line field, and its text stayed.

All marks on 123 and #+= were read by name. After changing the language to German, the keys were read "Zacharias" and "Übermut" (the German spelling alphabet), and "Zü" was typed. Emoji search takes letters too.

The final build ran the walk, the three touches, the double taps (`keys`; the comma excepted), the emoji panel and the letters in its search. The marks and German part (`more`) ran on a build from before the order and emoji cursor changes.

## Failed on the way

- The first version read I, then the letters, then the other two suggestions after Return. The key view lies over the suggestions, so the order was fixed.
- Opening the emoji panel once sent the cursor to the app behind.
- One run read nothing, because the Caption Panel switch was not on. `keys.sh` now checks it.
- T23's `voiceover.sh` with `PARTS=full`, as the task names it, was run on the final build too and read nothing, for the same reason: the switch stayed off and that script does not check. The `t23` part of `keys.sh` has the same steps (a longer walk, the same three touches) and passed on the final build.
- One walk ended early on VoiceOver's own start-up hint. It now starts on the first suggestion.

## State

The last run was without `--keep`. The app, its keyboard and its data were removed. VoiceOver and the Caption Panel are off.

## Not verified

- `keys.sh` as one whole run on the final build, and its `more` part (marks, German) on that build.
- T23's own `PARTS=full` run with captions on the final build (above).
- Languages other than English and German with VoiceOver.
- Caps Lock by VoiceOver (a double tap on shift twice).
- Touch typing and direct touch typing modes of VoiceOver.
- The long-press accents with VoiceOver.
- The sideways iPhone and iPad.
- Where the cursor goes when the emoji panel closes.
- The sound itself. Only the captions were read.
- The iPhone 18 Pro.
