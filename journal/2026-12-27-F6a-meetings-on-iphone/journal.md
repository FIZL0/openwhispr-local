# F6a: meetings on the Test iPhone

Result: everything worked on the **Test iPhone** (iPhone 15 Pro, iOS 27). No app code had to change. Only the check
script (`journal/2026-12-26-F6-meeting-summary/iphone.sh`) had faults, now fixed. The last run, without `--keep`, passed
end to end, clean-up included.

## Numbers from the last run

From `app-log.txt` in this folder:

- **Meeting mode**: 154.7 s recorded, transcribed 1 s after the end. Memory while recording: 712 MB.
- **Speakers**: 2 speakers in 38 turns, found in 2.0 s. App memory then: 128 MB.
- **Summary model** (Qwen 3.5 2B): 18.7 s in total. 906 prompt tokens in 3.6 s, 403 reply tokens in 13.8 s.
  App memory 308 MB, 3068 MB free.
- Two earlier runs: summary in 16.6 s and 17.3 s, speakers in 1.9 s.

## Turns

`check-turns.py` (in the F6 folder) compares the exported transcript with `two-speakers.txt`. The script has 416 words.
404 of them are found in the export, and all 404 have the right **Speaker**. The same holds for the Markdown and the
plain text file. The log's 38 turns are stretches of voice. The export has 27 paragraphs, as it joins the stretches of one
**Speaker**: the script's 26 lines and the repeated start (below). `iphone.sh` now runs this check too. That line was
added after the last run, and tried on the files of that run only.

## Checked on the phone

- The title was edited.
- **Speaker** 1 was named Ryan. The name shows in the summary, the speakers list and the export.
- Both files were saved to Files and pulled back. `exported.md` and `exported.txt` here are those files.
- Delete: the app's log says the meeting folder is gone, and the list says "None yet."

## Not perfect

- "Go ahead." and "Good." are missing from the transcript. They are very short sentences, right before another sentence
  of the same speaker. The speech model probably leaves them out, but this is not proven. They are far from the
  **Chunk** edges (51 s and 114 s). A follow-up is filed.
- "checkout page" was heard as "checkup page".
- Summary quality: the last run left out that Speaker 2 writes to the photographer. It also says "the launch in April"
  (it is 19 March, as it says elsewhere) and that the budget "is reduced to 1200 euros" (1200 was the plan). The two earlier runs gave "ask the
  marketing team" to Speaker 2 (it was Speaker 1), and said "send a new offer to the photographer" (the real ask is to
  get one from her). The screen already says the summary can be wrong.
- The transcript ends with the first sentences again. The meeting ran a few seconds past the 147.8 s wav, and the
  test input starts again. Not an app fault.

## Script faults fixed

- Return on the dictation keyboard instead of Done.
- The cursor is put at the end of the title.
- The name field in the alert has no identifier, so it is found by its placeholder.
- The folder query matched the app itself and opened Instagram's folder. Nothing was saved there: its item count stayed
  at 13. Now it is a cell query, and the open folder is checked before saving.
- Save is tapped by screen position, because WebDriverAgent gives places in the Files sheet from the sheet's own corner.
- File names with spaces are handled.

## Runs

- `tools/device-test.sh` on main stops at "Keyboard last opened", pushed below the screen by the Meetings row. F13's
  branch has the fix, so these runs used F13's copy of the script (not committed here). Until F13 lands, the command in
  the header of `iphone.sh` fails on main.
- Mistake: one run started while the one before was still cleaning up. The lock lets the same owner in twice, and the
  first run freed it. For a few seconds the second only read the screen and copied logs, while comeover's T47 held the
  phone.
- Another run lost the app midway. It was uninstalled under it, probably by a run of F13 (same app, not proven).
  The lock is filed as T10; the uninstalling is only noted here.

## Pictures

- `meeting.png`: the models, writing the summary, the meeting from the top down to the transcript.
- `name-export-delete.png`: the title, naming, named, the two share sheets, delete, the empty list.
- `named-speakers.png`: the new name in the speakers list, from an earlier run with the same build.

## Not verified

- A cleanup server from the phone. The desktop's firewall blocks the phone.
- A meeting of hours.
- Real voices in a room through the microphone. The wav goes in place of it: two synthetic voices.
- A phone with 6 GB of memory.
- The iPhone 18 Pro. It is not here.
