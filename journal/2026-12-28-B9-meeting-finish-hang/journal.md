# B9: a meeting's speakers or summary that could wait for ever

On main, a speaker search (Core ML) or a Summary model request (llama.cpp) that never returned left the meeting on that
step for ever, and every later meeting waited behind it. Now each step has a limit, what hangs is let go of, and the
meeting goes on: without speakers the summary still follows, and without a summary the meeting says so and can be tried
again.

## Reproduced on main, before the fix

`MeetingFinisher` needs UIKit, so main's code for one meeting was first moved, unchanged in what it does, to
`ios/Sources/App/Meetings/Summary/MeetingFinishWork.swift`, with its parts passed in (commit "B9 The work after a
meeting's transcript is testable on Linux ... (wip)"). That is main's logic, not main's file.

On that commit `ios/tests/MeetingSummaryTests.swift` FAILED, 7 failures in 38 tests. From its output:

    line 152: expected an end; it is still at [... MeetingFinishWork.Step.speakers]
    FAILED: a speaker finder that never returns: the summary still follows, and the next meeting
    line 161: expected an end; it is still at [... MeetingFinishWork.Step.summary(1, 1)]
    FAILED: a Summary model that never returns: the meeting says so, the next goes on, and it can be tried again
    line 175: expected an end
    FAILED: a meeting deleted while its speakers are looked for in vain ends it

After the fix: `MeetingSummaryTests ok (40 tests)`.

## Why B6's check missed it

B6's check used a hung transcriber and voice detector in `SessionControllerTests`, which is dictation only. The steps
after a meeting's transcript are other code (`MeetingFinisher`) that no test ran, because it needed iOS. B8 fixed only
the meeting's transcription and filed this.

Why F2's check missed B6: it timed three good dictations, and none hung.

## Choices

- The limits are wide: 120 s plus a quarter of the meeting's length for the speakers, 600 s for each request to the
  Summary model. On the iPhone 15 Pro the speakers of a 2.5 minute meeting took 2 s, and a summary 18 s. Nobody waits in
  front of these steps, and old or hot phones are slower.
- Time while the app is suspended does not count (`withDeadline`, `step: 1`), as in B8.
- A hang counts as a failed try in `tries.json`, so a meeting whose step hangs is tried by itself at most 3 times.
- While 2 speaker searches that were let go of still run, no more are started (`mostHungSearches`): each may keep one of
  the few threads that all Swift tasks share, dictation too. The screen does not say so; the summary is still written.
- No cap for the Summary model: it runs on its own queue, and `MemoryBudget` refuses to load another when memory is
  short.
- Deleting a meeting while its speakers are looked for now ends at once too. A search that was let go of can run on for
  a moment beside the next meeting's work.

## Spec review

Fixed: the cap counted every search that ran over its limit, for good, and missed those of deleted meetings. Now it
counts the searches that still run. Kept, though the task did not name them: the cap, `-testFinishHangs` for the run on
the iPhone, and the new file, without which no Linux test could run this code. The Linux tests call the work for one
meeting after the other; `MeetingFinisher`'s own queue only runs on the iPhone.

## Checks

`tools/check.sh` passed.

## On the Test iPhone (iPhone 15 Pro, iOS 27)

`iphone.sh` recorded two meetings (40 s and 30 s) in a test build of the final code, where the first speaker search and
the first Summary model request never return (`-testFinishHangs`). `app-log.txt` and `iphone.png` are from that run:

- The first meeting's speakers were let go of at 15:19:17, and its summary was begun.
- That summary was let go of at 15:29:43, after its 600 s. The meeting said "The summary could not be written."
- The second meeting followed at once: speakers in 1.2 s, summary in 18.8 s.
- A tap on "Write the summary" then gave the first meeting its speakers and its summary, in 8 s.

The script passed, and the app was removed again.

## Not verified

- A real hang inside Core ML or llama.cpp. None could be set off; the test build's hang blocks its thread before the
  model is called (`-testFinishHangs`).
- How much memory a real one keeps.
- The limits on older or hot phones, and with meetings of an hour or more.
- The iPhone 18 Pro. It is not here.
