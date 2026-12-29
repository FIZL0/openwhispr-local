# The X stays while the keyboard is processing, as Cancel

The code, the Linux tests and the docs are done. It has not been seen on an iPhone: that is F34a, with `cancel.sh` in
this folder, which has never been run.

## What it does

- The round X of listening stays in its place through transcribing and cleaning, with VoiceOver's name Cancel.
- A tap puts the keyboard at rest at once, whether or not the app answers. No keyboard inserts that text later.
- The app stops the work and is ready for the next dictation at once, also when a model hangs.
- What was said stays in Recent: the words when they were heard, else the recording, with Try again.

## Decisions

- Before there are words, the recording is kept. The task names only "words already heard", but also says that a cancel
  by mistake loses nothing.
- Cancel is a flag of its own in the stop message (`isCancelled`), not `isDiscarded`: a Discard can reach the app just
  after a recording stopped by itself, and must still leave nothing.
- Only the newest stop message lies in the App Group, so a quick Cancel can take the place of the Stop before it. The
  app then ends the recording and keeps it.
- A cancelled ID is in a second shared list, `owl.keyboard.cancelled`. Without it the keyboard would delete a late text
  as already dealt with.
- A cancelled Ribbon 1 may be hanging or just working. The app lets go of it only if it has not returned 5 s after it
  began (30 s when it was not loaded yet: a first load takes 11 to 12 s). The next dictation records at once, but its
  transcription waits for that. The spec review found that it would otherwise hang behind the first one. The voice detector is small, so it is let go of at once.
- The keyboard's own recording has a Cancel too, while it waits for the last samples. It keeps the recording.
- A recording with no speech in it is kept as well when it is cancelled before anyone has listened to it.

## Changed in an older test

"a stretch that hung during the recording is let go before the whole recording is run" now expects the transcriber to be
let go of twice: the first stretch, cancelled at once, still hung when it was looked at again.

## Not verified

- Anything on the iPhone 15 Pro: the picture of processing and a real cancel. Left for F34a, as this session's context
  had grown past the runner's limit.
- VoiceOver by ear, and the iPhone 18 Pro.
- A hang inside Core ML itself. The tests use a stand-in that never returns.
