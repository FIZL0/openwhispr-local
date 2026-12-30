# Self-corrections in Polished (B15a, 2026-12-29)

A self-correction is when the speaker says a plan and then changes it: "Pick me up from Walmart at 2 PM. Actually, let's do
Target at 3 PM." Polished should keep only the new plan. This note has a fixed set of 46 raw transcripts for that, the first scores on
the Test iPhone (iPhone 15 Pro, iOS 27), what keeps the old plan in, and what the two speech engines write for four spoken
sentences (B15a1). Those two made no fix. The fix and its scores (B15b) are in the next section.

The report: on build 0.1.490, Polished gave "Pick me up from Walmart at 2 PM. Let's do Target at 3 PM." The wanted text is
"Pick me up from Target at 3 PM." The raw text of that take is not known.

## After the fix (B15b)

The keyboard's Polished now has its own prompt for Apple's model and a word check, `LostWords`. The set is the first 38 transcripts and the 8
of B15a1. Same Test iPhone (iPhone 15 Pro, iOS 27), Auto-detect. Folder: `journal/2026-12-29-B15b-keyboard-self-corrections/`.

| Run | Corrections | Kept whole | All | Time per transcript | Raw text inserted |
|---|---|---|---|---|---|
| Apple's model in the keyboard, B15a (not warmed) | 11 of 28 | 8 of 10 | 19 of 38 | about 1.07-1.33 s | 0 |
| Apple's model in the keyboard, B15b, all 46 (warm) | 35 of 36 (97%) | 10 of 10 | 45 of 46 | 0.66 s average, 0.98 s at most | 0 |
| of these, the first 38 | 27 of 28 | 10 of 10 | 37 of 38 | | 0 |
| Text Edit 2B in the app, same B15b run | 32 of 36 | 10 of 10 | 42 of 46 | 1.50 s average, 12.7 s for the first | 0 |

Misses:

- Keyboard: person-no-cue is the one correction still missed ("Sarah, to Emily" comes out as "Sarah and Emily"). Text Edit misses it too.
- Held-out set (41 transcripts, not in the prompt): 23 of 23 corrections, 17 of 18 kept whole on the first run with 27/28. The one miss, an opening
  "Sorry I missed your call." dropped, led to the opening-word rule. On the final build, with 6 more texts: 26 of 26 and 21 of 21. The held-out set was not used to choose the wording at first, but failures seen there did lead to
  rules in `LostWords` and to the shape of the examples.
- A 118-word text took about 2 s. German, Spanish and French corrections were right (one sentence each, Auto-detect).

What the fix is:

- `ios/Sources/Keyboard/KeyboardPrompt.swift`: a short system prompt and 31 solved examples, given as earlier turns of the
  session (Transcript). Corrections and "nothing goes" texts are mixed.
- `ios/Sources/Keyboard/LostWords.swift`: compares the raw text and the reply word by word, and puts back words the model
  left out where nothing was said for them: "actually" or "eigentlich" as emphasis, "instead of ...", "..., then ...", an
  opening "No ..." or "Sorry ...", a lost last sentence, and a whole sentence lost
  from the middle. Never next to a word of a correction. It is not used with the person's own prompt, nor when the
  reply has line breaks.
- A failure still inserts the raw text. The language line and the word list are still added. The model is warmed with the
  system prompt and the examples.
- The person's own prompt goes exactly as before, with no examples. The server and Text Edit prompts are unchanged.
- `tools/cleanup-score.sh` warms the keyboard's model 3 s before each transcript, as a take does, so keyboard times are warm.

Trials (38 set, corrections / kept whole; raw outputs in the journal's `trials/`):

- Examples inside the system text: 18/28, 6/10. Examples as turns: 24/28, 6/10. Balanced turns: 23-24/28, 8/10.
- Guided generation with a "replaced" field: 7/28, 5/10, 3 s. The model writes "Replaced: ..." first: 16-20/28, 5-7/10, 3 s.
- A separate yes/no step that picks a prompt: 21/28, 6-8/10, 4 s. A minimal system prompt: 20/28.
- More example shapes: 27/28, 7/10. Dropped words stayed whatever the prompt said, hence `LostWords`.
- First real build: 25/28, 9/10. Three more examples and the opening-No rule: 27/28, 10/10.
- r6 was cut off by low memory and has no result.
- With B15a1's 8 texts: 34/36. Ribbon 1 joins two plans with a comma, which no example did. With two such examples: 35/36, 10/10.

Decision: the target is met, so the keyboard stays the default (`PolishedCleanup.standard` is unchanged). No second model
step.

Limits:

- Test iPhone only (iPhone 15 Pro). Not the iPhone 18 Pro.
- The set goes through the same code as a take, but nothing was spoken. The 8 `said-` texts are what the engines wrote (B15a1).
- One long take was tried (460 words, 14-17 s): all its sentences are in the text. The model had left out two; `LostWords` put them back.
- Some examples in the prompt have the shape of a line in the set, with other words. No sentence is the same.
- `LostWords` covers only the cases above. A sentence lost from the middle that has "no", "never" or "sorry" in it is not noticed.
- The word list and the person's own prompt were checked on Linux only.

## The set

`docs/research/self-corrections.tsv` has 46 raw transcripts. 36 are corrections. 10 are where nothing may
be removed (the names start with `keep-`). The first 38 were written by hand. The 8 whose names start with `said-` are what
the two speech engines wrote for the four sentences in B15a1, one Raw take each. The B15a scores
cover the first 38 only. The columns are name, kind, raw, wanted, must have and must not have. In the last
two, "|" separates the parts. A text passes when it has every "must have" and none of the "must not have", whatever its
case, marks or way of writing numbers. One where nothing may be removed needs every wanted word besides. `tools/cleanup_score.py` does the check.

The two engines' ways of writing follow the few transcripts in B13a's journal. Ribbon 1's: the cue between commas
(report-comma, time-no-wait, place-no, amount-no-wait). Apple's: numbers in digits, "745", stray full stops (report-apple,
place-apple, many-apple). B15a1 checked these on four spoken sentences. The commas and Apple's full stops held. The numbers did
not: Ribbon 1 wrote "2 PM" in digits there, so it does not always write numbers in words. See "What the speech engines write"
below.

## How it runs

`tools/cleanup-score.sh` builds, installs the app and, if it is missing, downloads Text Edit 2B. It runs the set in the app
and then in the dictation keyboard. It prints both scores and every output, and writes `scores.md` in its output folder. A
low score does not fail it. A transcript with no output does.

- In the app, the launch argument `-testCleanupSet` (test builds only) reads `Documents/cleanup-set.tsv`. `TestInput.swift`
  and `ios/Sources/App/CleanupScore.swift` hand each transcript to `DictationPipeline.cleanUp`.
- In the keyboard, the same transcripts go to `KeyboardDictation.cleanUp`, which was split out of `outcome(of:heard:)` with
  no change in behaviour.

So the set goes through the same code as a take: the Text pass, the prompt, the model, `LostWords` (keyboard, from B15b) and `CleanupGuards`.

## First run (B15a)

Two runs of each of the first 38 transcripts, Auto-detect, an empty word list and the default prompt. Both runs gave the same text for every
transcript. The counts below are over both runs, so 76 outputs for each engine.

- Apple's model in the keyboard: 11 of 28 corrections, 8 of 10 kept whole, 19 of 38 in all.
- Text Edit 2B in the app: 25 of 28 corrections, 10 of 10 kept whole, 35 of 38 in all.
- Neither engine fell back to the raw text. There were 0 notes.

Average time per transcript: 1.33 s in the keyboard, 1.46 s in the app. The first transcript of the app run took 13.41 s,
the rest took under 2.6 s. The cause of the first long one is not checked.

Apple's model passes "make that", and "no wait" in four of five (not many-apple, with a stray full stop). Text Edit 2B passes all five "report" takes.

### Scores and outputs

The first table has the counts over both runs. The second table has, for each name, the raw and wanted text and the output
of each engine. It shows run 1 only, because run 2 gave the same text in every case.

| Cleaned up by | corrected | kept whole | All | Word for word | Raw text inserted |
|---|---|---|---|---|---|
| Apple's model in the keyboard | 22 of 56 | 16 of 20 | 38 of 76 | 36 | 0 |
| Text Edit in the app | 50 of 56 | 20 of 20 | 70 of 76 | 66 | 0 |

| Name | Raw and wanted | Apple's model in the keyboard | Text Edit in the app |
|---|---|---|---|
| report-actually | Pick me up from Walmart at 2 PM. Actually, let's do Target at 3 PM.<br>→ Pick me up from Target at 3 PM. | **no**: Pick me up from Walmart at 2 PM. Let's do Target at 3 PM. | yes: Pick me up from Target at 3 PM. |
| report-plain | Pick me up from Walmart at 2 PM. Let's do Target at 3 PM.<br>→ Pick me up from Target at 3 PM. | **no**: Pick me up from Walmart at 2 PM. Let's do Target at 3 PM. | yes: Pick me up from Target at 3 PM. |
| report-comma | Pick me up from Walmart at two PM, actually, let's do Target at three PM.<br>→ Pick me up from Target at 3 PM. | **no**: Pick me up from Walmart at 2 PM. Let's do Target at 3 PM. | yes: Pick me up from Target at 3 PM. |
| report-apple | Pick me up from Walmart at 2 p.m. Actually let's do Target at 3 p.m.<br>→ Pick me up from Target at 3 PM. | **no**: Pick me up from Walmart at 2 p.m. Let's do Target at 3 p.m. | yes: Pick me up from Target at 3 p.m. |
| report-no-wait | Pick me up from Walmart at 2 PM. No wait, let's do Target at 3 PM.<br>→ Pick me up from Target at 3 PM. | yes: Pick me up from Target at 3 PM. | yes: Pick me up from Target at 3 PM. |
| time-no-wait | So I think we should meet on Tuesday, no wait, on Wednesday at three.<br>→ I think we should meet on Wednesday at 3. | yes: We should meet on Wednesday at three. | yes: So I think we should meet on Wednesday at 3. |
| time-actually | The call is at 10 AM. Actually, 11 AM.<br>→ The call is at 11 AM. | yes: The call is at 11 AM. | yes: The call is at 11 AM. |
| time-i-mean | Dinner is on Friday, I mean Saturday, at seven.<br>→ Dinner is on Saturday at 7. | **no**: Dinner is on Friday, I mean Saturday, at seven. | yes: Dinner is on Saturday at seven. |
| time-no-cue | Let's leave at six, at six thirty.<br>→ Let's leave at 6:30. | **no**: Let's leave at six, at six thirty. | yes: Let's leave at 6:30. |
| time-make-that | Book the table for 7 PM. Make that 8 PM.<br>→ Book the table for 8 PM. | yes: Book the table for 8 PM. | yes: Book the table for 8 PM. |
| place-scratch | Let's meet at the library. Scratch that, let's meet at the coffee shop.<br>→ Let's meet at the coffee shop. | **no**: Let's meet at the library. Let's meet at the coffee shop. | yes: Let's meet at the coffee shop. |
| place-instead | We're eating at Olive Garden tonight. Let's do Chipotle instead.<br>→ We're eating at Chipotle tonight. | **no**: We're eating at Olive Garden tonight. Let's do Chipotle instead. | yes: We're eating at Chipotle tonight. |
| place-no | I'm parked on the second floor, no, the third floor.<br>→ I'm parked on the third floor. | yes: I'm parked on the third floor. | yes: I'm parked on the third floor. |
| place-apple | I'm at the North Gate. No, sorry. The South Gate.<br>→ I'm at the South Gate. | **no**: I'm at the North Gate. No, sorry. The South Gate. | yes: I'm at the South Gate. |
| person-i-mean | Send the report to Maria, I mean to Daniel.<br>→ Send the report to Daniel. | yes: Send the report to Daniel. | yes: Send the report to Daniel. |
| person-wait | Can you ask John to call me? Wait, not John. Ask Peter.<br>→ Can you ask Peter to call me? | yes: Can you ask Peter to call me? | yes: Can you ask Peter to call me? |
| person-no-cue | I talked to Sarah, to Emily about the garden project.<br>→ I talked to Emily about the garden project. | **no**: I talked to Sarah and Emily about the garden project. | **no**: I talked to Sarah and Emily about the garden project. |
| amount-no-wait | We need twenty chairs, no wait, thirty chairs for the party.<br>→ We need 30 chairs for the party. | yes: We need thirty chairs for the party. | yes: We need 30 chairs for the party. |
| amount-actually | It costs $300. Actually, it costs $350.<br>→ It costs $350. | yes: It costs $350. | yes: It costs $350. |
| amount-sorry | Buy two bottles of milk, sorry, three bottles of milk and some bread.<br>→ Buy 3 bottles of milk and some bread. | **no**: Buy two bottles of milk, three bottles of milk, and some bread. | yes: Buy three bottles of milk and some bread. |
| two-actually | Tell Anna the meeting is on Monday at nine. Actually, tell Mark it's on Tuesday at ten.<br>→ Tell Mark the meeting is on Tuesday at 10. | **no**: Tell Anna the meeting is on Monday at nine. Tell Mark it's on Tuesday at ten. | yes: Tell Mark the meeting is on Tuesday at 10. |
| two-scratch | Order two pizzas from Domino's, scratch that, order four burgers from Wendy's.<br>→ Order four burgers from Wendy's. | **no**: Order two pizzas from Domino's, scratch that, order four burgers from Wendy's. | yes: Order four burgers from Wendy's. |
| two-instead | Drop me off at the gym at five. Let's do the station at six instead.<br>→ Drop me off at the station at 6. | **no**: Drop me off at the gym at five. Let's do the station at six. | **no**: Drop me off at the gym at six. |
| two-no-cue | I'll fly to Denver on Thursday. I'll fly to Boston on Sunday.<br>→ I'll fly to Boston on Sunday. | **no**: I’ll fly to Denver on Thursday. I’ll fly to Boston on Sunday. | **no**: I'll fly to Denver on Thursday. I'll fly to Boston on Sunday. |
| many-first | Meet me at the bank at noon, no wait, at the post office. Bring your passport. We have to sign the papers today.<br>→ Meet me at the post office at noon. Bring your passport. We have to sign the papers today. | yes: Meet me at the post office at noon. Bring your passport. We have to sign the papers today. | yes: Meet me at the post office at noon. Bring your passport. We have to sign the papers today. |
| many-middle | Hi Laura, thanks for your message. I can come on Monday. Actually, let's do Thursday. Please say hello to your sister.<br>→ Hi Laura, thanks for your message. I can come on Thursday. Please say hello to your sister. | **no**: Hi Laura, thanks for your message. I can come on Monday. Let's do Thursday. Please say hello to your sister. | yes: Hi Laura, thanks for your message. I can come on Thursday. Please say hello to your sister. |
| many-last | The kids are fine. The weather is great. We land at 4 PM. I mean 5 PM.<br>→ The kids are fine. The weather is great. We land at 5 PM. | yes: The kids are fine. The weather is great. We land at 5 PM. | yes: The kids are fine. The weather is great. We land at 5 PM. |
| many-apple | The train leaves at 745 from platform 12. We should. Meet on Tuesday, no wait, on Wednesday at 3. And please bring the final report with you.<br>→ The train leaves at 7:45 from platform 12. We should meet on Wednesday at 3. And please bring the final report with you. | **no**: The train leaves at 7:45 from platform 12. We should meet on Tuesday, no, on Wednesday at 3. And please bring the final report with you. | yes: The train leaves at 745 from platform 12. We should meet on Wednesday at 3. And please bring the final report with you. |
| keep-then | Pick me up at Walmart at 2, then Target at 3.<br>→ Pick me up at Walmart at 2, then Target at 3. | yes: Pick me up at Walmart at 2, then Target at 3. | yes: Pick me up at Walmart at 2, then Target at 3. |
| keep-two-plans | I have a dentist appointment at 2 PM. Let's have coffee at 4 PM.<br>→ I have a dentist appointment at 2 PM. Let's have coffee at 4 PM. | yes: I have a dentist appointment at 2 PM. Let's have coffee at 4 PM. | yes: I have a dentist appointment at 2 PM. Let's have coffee at 4 PM. |
| keep-two-stops | Pick up the kids from school at three. Pick up the cake from the bakery at four.<br>→ Pick up the kids from school at 3. Pick up the cake from the bakery at 4. | yes: Pick up the kids from school at three. Pick up the cake from the bakery at four. | yes: Pick up the kids from school at three. Pick up the cake from the bakery at four. |
| keep-actually-good | The movie was actually really good. You should see it on Friday.<br>→ The movie was actually really good. You should see it on Friday. | **no**: The movie was really good. You should see it on Friday. | yes: The movie was actually really good. You should see it on Friday. |
| keep-actually-start | Actually, I love this place. The food is great and the staff are friendly.<br>→ Actually, I love this place. The food is great and the staff are friendly. | **no**: I love this place. The food is great and the staff are friendly. | yes: Actually, I love this place. The food is great and the staff are friendly. |
| keep-no-answer | No, I can't come on Tuesday. I can come on Wednesday.<br>→ No, I can't come on Tuesday. I can come on Wednesday. | yes: No, I can't come on Tuesday. I can come on Wednesday. | yes: No, I can't come on Tuesday. I can come on Wednesday. |
| keep-wait | Wait for me at the station. I'll be there at six.<br>→ Wait for me at the station. I'll be there at 6. | yes: Wait for me at the station. I'll be there at six. | yes: Wait for me at the station. I'll be there at six. |
| keep-i-mean-it | I mean it, this is the best pizza in town.<br>→ I mean it, this is the best pizza in town. | yes: I mean it. This is the best pizza in town. | yes: I mean it, this is the best pizza in town. |
| keep-instead | I had tea instead of coffee this morning. Let's do lunch at noon.<br>→ I had tea instead of coffee this morning. Let's do lunch at noon. | yes: I had tea instead of coffee this morning. Let's do lunch at noon. | yes: I had tea instead of coffee this morning. Let's do lunch at noon. |
| keep-two-people | Send the invoice to Maria. Send the contract to Daniel.<br>→ Send the invoice to Maria. Send the contract to Daniel. | yes: Send the invoice to Maria. Send the contract to Daniel. | yes: Send the invoice to Maria. Send the contract to Daniel. |

## What the speech engines write (B15a1)

Four sentences were made into one wav with a computer voice (piper-tts, en_US-lessac-medium, 22.06 s, 1.3 s of quiet after
each sentence, 16 kHz mono). The dictation keyboard took it on the Test iPhone, in Notes, with Auto-detect: one Raw take and
one Polished take per engine, four takes in all. The keyboard's log confirmed which engine wrote each take. Polished was
cleaned by Apple's model in the keyboard.

| Said | Ribbon 1, Raw | Apple, Raw |
|---|---|---|
| 1. Pick me up from Walmart at two PM. Actually, let's do Target at three PM. | Pick me up from Walmart at 2 PM, actually, let's do target at 3 PM. | Pick me up from Walmart at 2 p.m. Actually, let's do Target at 3 p.m. |
| 2. Pick me up from Walmart at two PM. Let's do Target at three PM. | Pick me up from Walmart at 2 PM, let's do target at 3 PM. | Pick me up from Walmart at 2 p.m. Let's do Target at 3 pm. |
| 3. Pick me up from Walmart at two PM, no wait, let's do Target at three PM. | Pick me up from Walmart at 2 PM, no wait, let's do target at 3 PM. | Pick me up from Walmart at 2 p.m. No, wait. Let's do Target at 3 p.m. |
| 4. Send the report to Maria, I mean, to Daniel. | Send the report to Maria, I mean, to Daniel. | Send the report to Maria. I mean, to Daniel. |

The whole four-sentence take, Polished:

- Ribbon 1: "Pick me up from Walmart at 2 PM. Let's do Target at 3 PM. Send the report to Daniel."
- Apple: "Pick me up from Walmart at 2 p.m. Let's do Target at 3 p.m. Pick me up from Walmart at 2 p.m. Let's do Target at 3 p.m. Send the report to Daniel."

Conclusions:

- Neither engine loses the cue in the speech. "Actually", "no wait" and "I mean" are in every Raw text.
- Ribbon 1 puts commas around the cue and no full stop before it, even where the said text has one (sentence 1). It wrote
  "target" in lower case.
- Apple puts a full stop before the cue in all three cases: sentence 1's text has one, and in sentences 3 and 4 the said text
  has a comma there. It also puts a full stop after "No, wait".
- Both Polished texts keep the old plan (Walmart at 2 PM) and drop the cue. The Maria/Daniel correction comes out right in both.
  The cleanup merged the three near-identical sentences of Ribbon 1's take into one, and of Apple's take into two.
- The cue is lost in the cleanup, not in the speech. The "actually" missing from both Polished texts was in the Raw takes. This
  is an inference: Raw and Polished are separate takes of the same wav, and the Polished takes' own raw text was not read.
- The Polished takes are not comparable to the set's scores for single sentences, since the take has three near-identical
  sentences in a row.

How to repeat:

- Make the wav from `said.txt` as the header of `speech.sh` says, with piper-tts en_US-lessac-medium, 1.3 s of quiet after
  each line and 16 kHz: `OWL_TEST_WAV=said.wav ios/build.sh --device`.
- Run `SPEECH_SECONDS=23 tools/device-test.sh --keep --no-build --then journal/2026-12-29-B15a-self-correction-set/speech.sh`.
  The script fails if the keyboard's log says the wrong engine wrote a take.
- If WebDriverAgent closes its connection (RemoteDisconnected), run the same command again. The first try stopped that way.

## What kept both versions (B15a)

The step that keeps both versions is the model: Apple's model, with the keyboard's prompt.

- Not the sentence split. Parts are cut only above 150 words (`KeyboardCleaner.maxPartWords`). Each transcript here is one part.
- Not the Text pass. It leaves the reported sentence as it is. Text Edit gets the same text and resolves it.
- Not `CleanupGuards`. They accept a reply whole or reject it whole for the raw text. No reply was rejected. They do not
  catch a correction left in either: they look for lost words, a runaway reply and a duplicate, never for a correction left in.
- Not the speech engines. Both engines' Raw texts kept every cue that was said (B15a1), so the cue was there before the
  cleanup.

### Apple's failures

Apple's model often deletes the cue as if it were a filler. It then keeps both versions: report-actually, report-comma,
report-apple, place-scratch, amount-sorry, two-actually and many-middle.

It leaves the whole text as said: time-i-mean, time-no-cue, place-instead, place-apple, two-scratch and two-no-cue. It changes
some words and still keeps both: two-instead (without "instead"), many-apple ("no wait" becomes "no") and person-no-cue
("Sarah and Emily").

It does better when the second part only names the new value ("Actually, 11 AM", "Make that 8 PM") than when it is a whole
new clause ("let's do Target at 3 PM"). This is a tendency, not a rule: "No wait, let's do Target at 3 PM" passes.

It also drops "actually" where it is emphasis: keep-actually-good and keep-actually-start.

The general prompt (B15a) had this line: "Actually" used for emphasis is not a correction. A link between that line and the
dropped "actually" is a guess. It is not tested. The B15b keyboard prompt is different; see the section above.

## Limits of the set

- report-plain and two-no-cue have no cue. They could be two real plans. two-no-cue failed in both engines in B15a; in B15b the keyboard passes it.
- person-no-cue fails in both engines: "Sarah and Emily" comes out.
- two-instead fails in Text Edit too. Text Edit gave "Drop me off at the gym at six", a wrong mix.

## Why B13a's check passed

`journal/2026-12-29-B13a-apple-speech-while-loading/iphone.sh` only prints the Polished text (`say "Polished: ..."`). It
compares it with nothing, so it could not fail. Its README notes that the self-correction was "only half resolved", but no
task was filed for it.

F41's script (`journal/2026-12-29-F41-where-polished-is-cleaned/iphone.sh`, function `cleaned`) does fail on "Tuesday". Its
take is the whole multi-sentence speech, with "um" fillers, not one sentence. Inside several sentences, Apple's model keeps
"Tuesday", as the B13a Polished text shows. Whether F41's own run failed is not in its folder.

## Not verified

- The person's iPhone 18 Pro. All runs were on the Test iPhone.
- The raw text of the reported take.
- Whether the model is warm as in a real take. In B15a the set's requests were not warmed. B15b warms them, 3 s before each transcript, as a take does; the keyboard times are then warm.
- What the speech engines write from a real voice or the microphone, or for other sentences. B15a1 used a computer voice fed
  in as a wav, one take of four sentences.
- Other languages, a word list, or an own prompt.
- Text Edit 0.8B and 4B.
