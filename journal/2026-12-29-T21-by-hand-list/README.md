# T21: the "Try these by hand" list has 8 checks

The runner's "Try these by hand" list had 11 checks. The limit is 10. Now it has 8. The runner has no command to edit single checks, so its notes file (`.runner/outcome/by-hand.json`, not in git) was edited by a small script, as T7, T11, T16 and T20 did. No app code changed.

## What became of each check

| Check | Now | Why |
|---|---|---|
| F36c typing in Spanish, French, Italian, Polish, Portuguese on the iPhone | Dropped | Run here on the Test iPhone, passed. |
| F36 full keyboard on an iPhone 18 Pro, iPhone Duo, iPad | Dropped | 18 Pro: the look was run in the Simulator, passed; using it on the real phone merged into T1. iPad: stale, the app is iPhone-only (UIDeviceFamily 1) and the spec leaves iPad layout out. Duo: no such phone known here, and its Simulator runtime (24B91016s, about 8 GB) is not installed. Not fetched, since building a runtime's library cache was killed in T20. |
| F36d hearing the key clicks | Merged into F36b | One sitting with the full keyboard. |
| F36b own-finger swipes | Kept, reworded | |
| T1 iPhone 18 Pro | Kept, reworded | Now also asks to turn on Full keyboard. |
| T3, F2, F8, B6, F38, F35b | Kept unchanged | Sites block this machine; real voice; real phone call and Siri; the person's own iPhone; Bluetooth headset; VoiceOver by ear. |

## Languages on the Test iPhone

The script `languages.sh` ran through `tools/device-test.sh --then` on the Test iPhone (iPhone 15 Pro), in Notes, dark. Each sentence had words typed without accents that autocorrect should fix:

- "mañana tambien vamos a comer en casa" gave también.
- "je suis tres content d'etre avec vous" gave très and d’être.
- "non so perche oggi sono molto stanco" gave perché.
- "dziekuje bardzo za pomoc i milego dnia" gave dziękuję and miłego.
- "voce nao precisa fazer isso hoje" gave você and não.

Each language showed its own keys (ñ, AZERTY with an apostrophe key) and suggestions. `languages.jpg` shows them, from the first run.

The first run failed for French and Polish because the script expected the wrong text, not because of the keyboard. French got a curly apostrophe, which is right. Polish kept "twoja", since it is a word itself ("twoją" was expected). Both expectations were corrected, and the Polish sentence was changed. The second run, on the same build, passed all five.

## Full keyboard in the Simulator

An iPhone 18 Pro in the Simulator, iOS 27.2: a temporary device, the same test build, Full Access on, Contacts' First name field. The setting was written straight into the App Group's preferences file (`owl.settings.usesFullKeyboard`), since earlier tasks found the app crashes in the Simulator when it reads free memory.

`full-keyboard-18-pro.jpg`, left to right: letters after typing, 123, emoji, letters again, dark. Nothing is cut off, and the keys line up with iOS's globe and microphone row. Taps typed "Tello Te" as tapped. Dark followed with the keyboard open.

Tips for later: in the Simulator's keyboard list, use `tap id:KEYBOARDS`, then `tap id:AddNewKeyboard`, then swipe slowly to com.ryha.openwhisprlocal. The globe is iOS's and not in the snapshot. Hold it with a 1300 ms swipe on one spot (126,2502 px).

## State

The Simulator device is deleted and its lock is freed. The app is removed from the Test iPhone and its lock is freed, both by the script.

## Not verified

- The 8 kept checks.
- The full keyboard on the iPhone Duo.
- On the 18 Pro in the Simulator: suggestions (none showed in the name field), landscape, dictation.
- Canadian and Swiss French.
- Accents by long press in the five languages.
- The five languages in light.
- That the runner shows the shorter list. It does so only after T21 lands.
