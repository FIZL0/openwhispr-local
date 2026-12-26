# 2026-12-25 F12: text pass before cleanup

The text pass is a fixed set of rules. A transcript goes through it before it is inserted or cleaned up. It is
in `ios/Sources/Core` and is wired into `DictationPipeline.swift`.

## What was done

- `ios/Sources/Core/TextPass.swift`: the rules, in this order: spoken punctuation, removals, replacements, word
  list, fillers, stutters, spaces.
- `ios/Sources/Core/CustomWords.swift`: word list matching.
- `ios/Sources/Core/CommonWords.swift`: 11,137 common English words, generated from SCOWL levels 10 and 20, plus
  about twenty newer words.
- `DictationPipeline.swift`: calls the text pass.
- Tests: `ios/tests/TextPassTests.swift`, 27 tests.
- NOTICE entries, and the licence text in `docs/licenses/Apache-2.0.txt`.

## How it was checked

- The tests use typed transcripts. They do not use real speech.
- Polished was measured with the 2B model on the desktop's llama-server (CPU, temperature 0). There were 15
  distinct texts, most in both forms: with spoken punctuation as marks, and as words. The results were the same in
  both forms, except for line breaks. A line already broken after an unpunctuated line was joined into one line in 2
  cases: "Thanks for coming\nI will send..." gave "Thanks for coming. I will send...". "new line" as words gave the
  break.
- Speed: 1,000 words against 500 entries took about 1.6 to 2 s in an unoptimised build on the desktop.

## What failed

- Handy's 3-word window turned "Chat G P T" into "ChatGPT T". Letters said one by one now count as one word.
- Handy's filler rule dropped a sentence's full stop ("Let's go, um."). The stop is now kept.
- Hex's tidying would strip the dot of ".NET". The pass now touches only marks that stand alone.
- The 2B model turned "first point new line second point new line third point" into "1.\n2.\n3.". That loses words,
  with the pass and without it. Finding for F10: its guards should catch a reply that is much shorter than the input.

## Decisions

- Raw inserts the text after the pass. The outcome's `raw` keeps exactly what was heard. A failed cleanup inserts
  the text after the pass too.
- If the rules would leave nothing (a lone "Hmm."), the text stays as it was.
- Polished: the cleanup model gets everything except spoken punctuation, which stays as words. If cleanup fails, the
  pass reads the marks itself. Upstream's long prompt also tells other models to read spoken marks.
- Not read as marks, because they are often meant as words: "period", "colon", "dash", quotes and brackets. "comma",
  "new line" and others also stay after "a", "the", "Oxford" and similar, or before "of", "separated", "character"
  and similar. "this comma", "that new line" and "Nike's new line" stay too.
- "um", "ah" and "eh" go only when English is chosen, not with auto-detect.
- Near misses run for English and auto-detect. Other chosen languages match exactly only, because ThumbFree measured
  wrong changes in other languages.
- Guards beyond Handy, from ThumbFree's ideas:
  - At most 2 edits.
  - Sound-alike matches only from 5 letters.
  - Common words are never near-matched.
  - Digits must be equal, so "iPhone 14" is not "iPhone 15".
  - Function words ("it", "us") as entries are skipped by the pass and only go to the prompt.
  - ThumbFree's own common-word list is CC BY-SA, so SCOWL was used instead, which is permissive.
- Case shape: an entry with capitals of its own is written as in the word list. GITHUB gives GitHub. Handy would keep
  GITHUB and turn "Iphone" into "IPhone". An all-lowercase entry takes Capitalised or ALL CAPS from the text.
- Known limit: a rarer ordinary word outside the common-word list can still be taken for a close entry. "cradle"
  becomes Gradle for someone with Gradle in the word list. A longer word list would fix it, at about 300 KB.
- Replacements and removals have no setting yet. Their lists are empty unless code passes them.

## Not verified

- Speed on the iPhone. The 1.6 to 2 s figure is from the desktop only.
- How Ribbon 1 writes spoken marks in real speech.
- The 0.8B and 4B models.
