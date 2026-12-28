# 2026-12-27 F28: which cleanup model

Settings > Models now has a note on each cleanup model. It says how the model compares with the others. The default and
recommended model did not change. The note is in `ios/Sources/App/Settings/ModelsView.swift`.

## What was done

- `ios/Sources/App/Settings/ModelsView.swift`: a `comparison` note for each cleanup model. It is added to the end of
  the model's row notes:
  - 0.8B: "Fastest, but makes more mistakes".
  - 2B: "Best balance of speed and accuracy".
  - 4B: "Slowest, about as accurate as 2B".
- The task named 0.8B and 2B. It said "each cleanup model", and Models shows 4B on phones with 12 GB. So 4B got a note too.

## How it was checked

- 18 typed messy transcripts: 16 English, 1 German and 1 French. They were written before any model was run.
  The texts and times are side by side in [results.md](results.md). The transcripts are in `transcripts.tsv`.
- Each transcript went through the app's own text pass, prompt and guards (`DictationPipeline.clean`).
- The server was llama-server b13714, the app's llama.cpp version. It ran on the desktop's CPU with 6 threads, at
  temperature 0. The model files were the pinned ones, and their sha256 was checked.
- Times are the best of five runs for each text. The machine was busy (load about 20), so the times are rough.
  Mean times: 0.8B 0.77 s, 2B 1.19 s, 4B 2.12 s.
- An earlier pass used the median of three runs. Its means were 0.63 s, 0.88 s and 3.15 s. Late 4B times were
  disturbed by the load. In both passes the order was 0.8B, 2B, 4B for all 18 texts, and the texts were identical.
- Mistakes, by my own reading:
  - 0.8B: 7 of 18. The ones that matter most are #3 (it kept the taken-back "two loaves of bread"), #4 (it added
    "great") and #11 (it broke the sentence into "His initials."). The small ones are #7 (a run-on), #9 (a wrong
    comma), #12 (a missing comma) and #17 (a noun not capitalised).
  - 2B: 1 of 18. That is #7, where it left "keeps it keeps".
  - 4B: 0 of 18.
- The only text where 2B and 4B differ in mistakes is #7. One text is too little to call 4B better, so its note says
  "about as accurate".
- No reply was refused by the guards. No model answered or obeyed a transcript.

## On the Test iPhone

- On the Test iPhone (iPhone 15 Pro), F2 measured one text: 0.8B took 0.59 s and 2B took 1.39 s. See
  `journal/2026-12-26-F2-dictation-session/README.md`.
- Those runs used the phone's guessing of the next words. The llama-server runs did not. Guessing does not change the text.

## Simulator

iPhone 18 Pro, iOS 27.2, light mode: Models shows all three notes in full, nothing is cut off (`simulator.png`, taken with
`simulator.sh`). 2B is still the recommended one.

## How to run it again

1. Download llama.cpp release b13714 for Linux. Download the model files from the URLs in
   `ios/Sources/Core/CleanupModel.swift`.
2. Start the server: `llama-server -m MODEL.gguf -c 4096 -np 1 -t 6 --port 18328`.
3. Build the comparison. Use the Swift toolchain that AGENTS.md names. On Arch it needs the libncurses link that
   `ios/check.sh` makes:
   `swiftc -O -parse-as-library -swift-version 5 -module-name Compare ios/Sources/Core/*.swift journal/2026-12-27-F28-which-cleanup-model/compare.swift -o /tmp/compare`
4. Run it:
   `/tmp/compare http://127.0.0.1:18328 openwhispr-text-edit-2b-v1-q4_k_m journal/2026-12-27-F28-which-cleanup-model/transcripts.tsv 5`.
   The second argument is the model's ID. This run used 2B.

## Not verified

- The 18 texts were not timed on an iPhone.
- 4B's speed on any iPhone. It was not run on one, because the Test iPhone has too little memory for it.
- Real speech. The transcripts were typed.
- An iPhone 18 Pro.
