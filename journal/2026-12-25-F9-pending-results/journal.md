# 2026-12-25 F9: keep every dictation until the keyboard confirms it

Every dictation stays in the store until the keyboard confirms that it inserted the text. The rules are in
`ios/Sources/Core/PendingResult.swift`, in the shared core.

## What was done

- `ios/Sources/Core/PendingResult.swift`: `PendingResultStore` and the `PendingResult` it keeps.
  - `saveRaw` saves the raw transcript when cleanup starts.
  - `deliver` saves the result, then sends the result message.
  - `confirm` removes an entry once the keyboard has inserted its text.
  - `toRedeliver` gives what a keyboard that appears inserts within 30 s.
  - `recent` gives the rest. These are the **Recent** dictations.
- Tests: `ios/tests/PendingResultTests.swift`, 11 tests, passing on Linux.

## Decisions

- One JSON file per dictation, in `PendingResults/` in the App Group container. Not one list in the defaults. So the
  app and the keyboard never overwrite each other's changes. Writes are atomic.
- The 30 s window counts from when the entry was last saved: the result, or the raw transcript if the app ended
  during cleanup.
- While cleanup runs and the app is alive, the raw transcript is held back. So it is not inserted, and then the
  cleaned text as well. When the heartbeat (`SessionHeartbeat`) says the app is gone, the raw transcript is inserted
  with the "Cleanup failed" note.
- A failed save never stops the result being sent. `deliver` then returns false, so the app can log it.
- An empty transcript (no speech) is not kept. When the text pass leaves nothing of a transcript, the raw one is kept.
- `recent(cleaning:)` leaves out the dictation the app is cleaning up right now. A long cleanup passes 30 s, and its
  text is still inserted by itself.
- Recent has no size or age limit. An entry goes only when it is confirmed or deleted.
- Unreadable files are left alone.
- Confirm comes after the insert. If the keyboard ends between the two, the text is inserted twice, not never.

## Spec review

It found three gaps, all fixed here: Recent listed a dictation still being cleaned up, a transcript the text pass emptied
was not kept, and a failed save was silent.

## What failed

None.

## Checks

- `ios/check.sh` passes: all Linux tests and the iOS compile.

## Not verified

- The app and the keyboard on the iPhone using the store. Nothing calls it yet. F2 and F3 wire it in.
- Known limit: if the app is only suspended (heartbeat over 5 s old) in the middle of cleanup, the keyboard may insert
  the raw transcript and later get the cleaned text for the same dictation. So F3 should ignore a result for a
  dictation it already inserted.
