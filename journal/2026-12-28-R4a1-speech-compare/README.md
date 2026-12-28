# R4a1: wider speech comparison, Ribbon 1 vs Apple SpeechTranscriber (2026-12-28)

Result and table: `docs/research/keyboard-recording.md`, "Wider comparison (R4a1)". In short: Ribbon 1 is better in
English (6.2% vs 9.7% WER) and about even in German (3.1% both). Small sample, so "Use Ribbon 1" stands.

## Did
- Rebuilt the spike from commit fd55b60's `ios/` plus the spike files in `journal/2026-12-28-R4-keyboard-recording/spike/`.
  Built signed and installed on the iPhone 15 Pro under lock `owl-R4a1`.
- Downloaded Ribbon 1 with the new flag `-spikeModels -spikeRibbonOnly` (Text Edit is not downloaded).
- Ran `-spikeCompare` on 20 FLEURS dev clips (10 en_us, 10 de_de), in the app, not the keyboard.
- Scored with `spike/score.py`. Log: `log-9-fleurs-compare.txt`; references: `fleurs-refs.tsv`, both in the R4 journal folder.
- Uninstalled the spike app (checked in the app list) and released the lock.
- Edited spike files: `pick.py` takes the scratch folder as argument; `lockwait.sh` takes the lock name; `SpikeApp.swift`
  installs the speech assets for en-US and de-DE before Apple runs (both reported "nothing to install").
- New: `spike/pull.sh`, `spike/score.py`.

## Tried and failed
- The lock was held by another task; waited for it.
- Pulling the log with App Group `group.com.ryha.openwhisprlocal` failed (ContainerLookupErrorDomain). The signed test
  build uses `group.com.ryha.sideload.5`.
- The task mentioned a README in `spike/`; the rebuild notes are in the R4 journal's `README.md`.

## Not verified
- Noisy, spontaneous or accented speech (FLEURS is read speech).
- More than 10 clips per language.
- Languages other than en and de.
- The comparison inside the keyboard process (it ran in the app).
- Reference de08 has a typo ("aufzuhaltem") that counts against both engines.
