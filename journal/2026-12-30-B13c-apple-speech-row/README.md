# B13c: Apple's speech files in Settings

Settings > Models has a row under Ribbon 1, "Apple's speech files". It says whether Apple's speech files for the
dictation language are on the iPhone, and a Download button gets them from Apple on the person's tap, and only then.
The line under it says the keyboard uses them while Ribbon 1 gets ready. Result: on the iPhone 15 Pro (iOS 27), the
row showed French "not downloaded" until the tap, then "there" after about 15 s, and the dictation keyboard used the
files for a French take with Ribbon 1 held back (17.3 s in 0.53 s, text right). Italian took about 14 s. The row is
hidden before iOS 26, for languages Apple does not support, and in the Simulator, which has no SpeechTranscriber.

## What changed

- `ios/Sources/App/Settings/AppleSpeechRow.swift` (new): the row, and `AppleSpeechFiles`, which asks what is there,
  starts a download on a tap, and keeps the download going when the page is left.
- `ios/Sources/App/Settings/ModelsView.swift`: the row under Ribbon 1, and the small print. It said models come "from
  nowhere else" than Hugging Face; it now also names Apple's speech files and says nothing downloads before a tap.
- `ios/Sources/App/Settings/AboutView.swift`: the Privacy text says the network is used for speech files from Apple,
  as well as for models from Hugging Face.
- `ios/Sources/Keyboard/KeyboardAppleSpeech.swift`: `supportedLocale(for:)`, the language Apple would hear for the
  dictation language, there or not, for the app's download.
- `ios/build.sh`: compiles `KeyboardAppleSpeech.swift` into the app too, as the keyboard has it.
- `docs/superpowers/specs/2026-12-25-openwhispr-local-design.md`: the anti-goals line now lists Apple's speech files
  next to Hugging Face as the only outbound traffic.
- `GLOSSARY.md`: the term "Apple's speech files".

## Reproduced

The check FAILED on main before the fix. On main's test build on the iPhone 15 Pro, `iphone.sh` stopped with "not on
the iPhone's screen: name == 'status apple-speech'". Models had no such row (the first picture of `iphone.jpg`).

## After the fix

The same script on the iPhone.

- Run 1 (French): Auto-detect said "English (United States), on this iPhone". Estonian had no row. French said "not
  downloaded", still so after 90 s and after opening the page again. Tapped at 05:10:10; "there" at 05:10:25. The
  keyboard's French take, quoted: "Le train part à 7h45 du quai numéro 12. J'ai parlé du projet de jardin avec Marie."
- Run 2 (Italian): "not downloaded" for 90 s, then after the tap 0, 5, 25, 50, 70, 96 %, and "there" after 14 s.
- Run 3 (Spanish), with the language alone in the row: French and Italian "on this iPhone" from the runs before, although the app
  had been removed in between. Spanish "not downloaded" for 90 s and after opening the page again, tapped at 05:32:39,
  "on this iPhone" at 05:32:54.
- Run 4 (Portuguese), after the review's two fixes (one language released at the limit, not all; no row until a newly
  picked language is looked up), the code as committed: "not downloaded" until the tap at 05:54:10, "on this iPhone" at
  05:54:25. `tools/check.sh` passed on the same code.

`iphone.jpg`: main; then run 3's Auto-detect, Estonian, Spanish before, during and after the download; then run 1's
French take in the keyboard.

The Test iPhone keeps Apple's files for French, Italian, Spanish and Portuguese: the app has no way to delete them. For another run,
give `LANGUAGES` one that is not there.

Simulator pictures (iPhone 15 Pro, iOS 27.2; each state set with `-testAppleSpeech`): `light.jpg`, `dark.jpg`,
`largest-text.jpg`. The last picture of `light.jpg` is the real Simulator, where the row is hidden.

## Repeat

- The commands at the head of `iphone.sh` and `simulator.sh`.
- `french.wav` was `said.txt`, spoken by Kokoro (voice ff_siwis), 16 kHz, with 1.3 s of quiet at the end. Not kept;
  `said.txt` has the words.

## Decisions

- A file counts as there when the keyboard would use it, so the row asks `SpeechTranscriber.installedLocales`, not
  `AssetInventory.status`.
- The row names the language without the region. Files are per language, so the label for Italy's files would also
  cover Switzerland's Italian.
- Auto-detect means the iPhone's first language, as in the keyboard.
- No Delete button: iOS manages these files, and other apps may share them.
- No size is shown, as Apple does not say how big they are.
- AGENTS.md's hard rule still says only Hugging Face downloads. Left for the person to change, as it is their rule.

## Tried and failed

- The first version showed "French (Belgium)", the first by alphabet.
- A pick of the main region was written, then dropped when run 2 showed the files are per language and the label
  changed from Italian (Italy) to Italian (Switzerland).
- A run between them stopped because WebDriverAgent dropped the connection before it reached the row, and the app was
  gone from the iPhone afterwards.

## Not verified

- A real failed download (only the picture of it, by `-testAppleSpeech failed`).
- Closing the app or leaving it during a download.
- The limit on how many languages an app holds, and the release of another one to make room.
- iOS 26.
- iOS 17 to 25: the row is behind `#available`, and Speech's new symbols are weakly linked (checked with llvm-nm).
- The iPhone 18 Pro.
