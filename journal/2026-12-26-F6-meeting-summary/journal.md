# F6: speakers, summary, Meetings list and export

It has since run on the Test iPhone, see ../2026-12-27-F6a-meetings-on-iphone/journal.md.

Speakers, the summary, the Meetings list and export are built and compile. The logic is tested on Linux, and the summary
was checked with real models on the desktop. NOTHING of it has run on the Test iPhone yet. Another task (F15a) held the
phone, and this session had to end. That check is the follow-up task F6a.

## What it does

- **Meeting mode** can find speakers. This needs the optional **Speaker labels** download, 21 MB, using FluidAudio
  offline diarization.
- Speakers are numbered Speaker 1, Speaker 2, in the order they are first heard. A person can rename each one, for that
  meeting only.
- The summary has key points, decisions and action items. It uses the cleanup server's model if one is set, and not
  when that model is a Text Edit one. Otherwise it uses a **Summary model** on the phone. Otherwise it gives only the
  transcript.
- Speakers and the summary run after the recording. Older meetings get them too, once a model or a server is there.
- The Meetings screen lists the meetings. The meeting screen can edit the title, name the speakers, and export Markdown
  or plain text through the share sheet. Delete removes the meeting with its recording.
- Summaries store "Speaker 1". The names are put in when the summary is shown.
- Code: `ios/Sources/App/Meetings/Speakers`, `ios/Sources/App/Meetings/Summary` and `ios/Sources/App/Meetings/Views`.

## Checked on Linux

- `ios/tests/MeetingSummaryTests.swift`: 32 tests pass.
- `ios/build.sh --compile` passes.

## Checked on the desktop with real models

The prompt code was the app's own.

- llama.cpp b13714, the app's version, with Qwen 3.5 2B Q4_K_M and 0.8B Q8_0. Context 4096.
- qwen2.5:14b in Ollama, through `RemoteClient`.
- Inputs: the 2.5-minute two-person script (`two-speakers.txt`), a made-up three-topic meeting of 135 lines (about
  16,000 characters), and a 5-line German meeting.
- 2B on the short script: the launch moved to 19 March, the photographer took half a day, and hosting was kept. In one
  run all four tasks went to the right person. In a later run, with "in English" in the prompt, Speaker 2's tasks went
  to Speaker 1. So English is not named in the prompt.
- 0.8B made real mistakes. It kept the 1,800 euro price and mixed up the photographer and the hosting company.
- 14b was right on all of them.
- So the screen says the summary can be wrong.

## Failed first, then changed

1. Both small models repeated lines until the reply was full. Now a reply ends at the first repeated line.
2. A last part with only goodbyes made them invent points. Now the parts are all equally long.
3. Asked to merge notes, 2B copied the first part and lost the sports club part. On the phone the notes are joined in
   code. Only a server's model merges.
4. A German meeting got an English summary. Now the language is detected and named in the prompt.
5. Stopping at a repeated line also stopped at a line repeated under another heading. Now only a repeat in the same
   list counts.

## Fixed after the review

- "Write the summary again" deleted the old summary first. Now the old one stays until the new one is there.
- A summary written before the speakers were found is written again.
- When a server transcribed, the screen now says that who said what is partly a guess.

## Choices

- One meeting at a time. Dictation and recording go first.
- The summary runs on the CPU and the Neural Engine, never the GPU. iOS refuses the GPU in the background.
- Server **Chunks** have no word times. Their text is spread by length over the time somebody speaks.

## Not verified

- Everything on the phone: speakers found in the wav, speed, memory, the summary from the on-phone model, the screens,
  export and delete. The **Test iPhone** was held by F15a, and this session had to end.
- A cleanup server from the phone. The desktop's firewall blocks the phone.
- A meeting of hours.
- A phone with 6 GB of memory.
- The iPhone 18 Pro. It is not here.

## Phone check: follow-up F6a

- `make-wav.py` makes `two-speakers.wav` (147.5 s) from `two-speakers.txt`. Its voices are two Piper voices.
- Then run the two commands in the header of `iphone.sh`. The script has not run yet, so its taps may need fixing.
- The screenshots from that run go in this folder.
