# F36a2: the rest of the emoji draft is F36a1

No code changed, and nothing the person sees has changed.

The runner filed F36a2 by itself on 2026-12-29 at 02:43. F36a was reported as part done, with
"landed as part with nothing filed for the rest" (`.runner/run.log`), and no follow-up was named.

A follow-up did exist: F36a1, "Finish emoji in the full keyboard". It covers everything under "What is
left" in `journal/2026-12-29-F36a-emoji-draft/README.md`: copying the draft in, the wiring, the emoji
names, the Unicode licence, the docs and the iPhone 15 Pro check. F36a1 was already running in the other
slot (since 02:44, together with F36d) when this task was read.

F36a's own check holds: the draft and its README are both in the journal.

Decision: the draft is not wired in or compiled here. That would be the same work twice, in the same
files (`FullKeyboardView.swift`, `ios/build.sh`, `NOTICE`), and it would clash at the merge. The draft is
left as it was, since F36a1 is reading it.

## Not verified

- The draft is still not compiled or run by this task. F36a1 does that.
