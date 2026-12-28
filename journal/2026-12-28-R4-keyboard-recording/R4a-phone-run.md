# R4a: measured on the iPhone 15 Pro (iOS 27)

Findings: `docs/research/keyboard-recording.md`. Logs here: `log-1` … `log-8` (one line per event, with the process's
memory). Screenshots: `permission-prompt-in-notes.png`, `alarm-ringing-while-recording.png`.

## Did
Rebuilt the spike, added a hand-over button, ran recording, permission, hide, app switch, Clock timer, Apple speech,
language download, Foundation Models, Ribbon 1 and Text Edit in the keyboard, and the hand-over.

## Tried and failed
- First build: no recording (`mediaDevices` undefined) until the keyboard's Info.plist had the microphone text.
- The phone lock taken with `AGENT_SLOT` set was freed by another project's slot; take it with `env -u AGENT_SLOT`.
- A WebDriverAgent left running but not answering: `ios kill com.ryha.wda.xctrunner`, then `up`.
- To get a fresh keyboard process: `ios kill --pid=N`.

## Phone state after
Spike's data reset, app uninstalled, lock released. The Clock timer is back at 8 s. A few empty notes in Notes.

## Not verified
- Speech quality beyond one English clip. 20 FLEURS clips (en, de) and the code to compare them are ready
  (`spike/pick.py`, `spike/SpikeRibbon.swift`, `compare()` in `spike/SpikeApp.swift`, `-spikeCompare`); stopped by
  the session's context limit. Filed as a follow-up.
- Whether first words are cut as heard: no one speaks to this phone; only the time to first audio is measured.
- A real phone call (no way to place one here). Only a Clock timer, once.
- Return to the host app after a hand-over, and Text Edit 2B inside the keyboard (0.8B already does not fit).
- Phones with less memory than 8 GB, iOS 26, an iPhone 18 Pro (none here).
