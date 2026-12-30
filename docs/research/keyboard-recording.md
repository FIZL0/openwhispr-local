# Dictating from the keyboard with the app closed (R4a, 2026-12-28)

**Yes, build it.** On the iPhone 15 Pro (iOS 27) the keyboard can record, transcribe with Ribbon 1 itself, and clean
the text with Apple's on-device model, with our app closed and never opened. Text Edit does not fit in a keyboard.

Logs and screenshots: `journal/2026-12-28-R4-keyboard-recording/` (`log-1` … `log-8`). Spike sources: `spike/` there.
The method is Hex's (MIT, commit `0b1583898fa540ce56d1028b6f500183b397801b`, `ios/HEXKeyboard/`): a hidden
`WKWebView` in the keyboard records with `getUserMedia` under the app's microphone permission.

## Recording

- Records in **Notes, Safari and Messages** (message body), app closed. In Messages' "To:" field iOS showed its own
  keyboard instead of ours.
- **Needed:** `NSMicrophoneUsageDescription` in the *keyboard's* Info.plist too. Without it
  `navigator.mediaDevices` is undefined and nothing records (`log-1`). Add `NSSpeechRecognitionUsageDescription` as
  Hex does.
- **Permission prompt:** only if the app never asked. It shows over the host app, with the app's name and the app's
  usage text (`permission-prompt-in-notes.png`); recording starts on Allow. No prompt afterwards.
- **Tap to first sound:** 285–301 ms with the web view made when the keyboard appears (398 ms on the first take
  after the permission prompt); 390–396 ms when it is made on the tap. Make it when the keyboard appears. Speech in the first ~0.3 s after the tap is not in the recording.
- **Keyboard memory:** 14 MB idle, 16–19 MB recording. The keyboard's limit is 176 MB.

## Speech to text inside the keyboard

| | Ribbon 1 | Apple SpeechTranscriber |
|---|---|---|
| Fits | yes: 47–52 MB loaded, 62 MB peak | yes: 20 MB |
| Load | 12.1 s the first time after install, 0.18 s after | none to speak of |
| 16.9 s of English speech | 0.23–0.30 s | 0.45 s |
| Text on that clip | correct | the same words |
| Languages | the app's own list, as in the app | 45 locales on this iPhone |
| Needs a download | the app's Ribbon download, already there | per language; English was there |

- Apple's assets **download without any iOS prompt** (German: 12.3 s, from the keyboard). Hex downloads them that
  way; our rule allows it only on the person's tap.
- Speech recognition permission was never granted (status 0) and transcription still worked.
- Quality is compared on 10 clips per language, run in the app: see [Wider comparison](#wider-comparison-r4a1-2026-12-28) below.

**Use Ribbon 1.** It is the desktop's model, it is already downloaded, and it fits with about 110 MB to spare.
Neural Engine memory did not show in the keyboard's footprint. Hex's kill guard and memory gate should come with it
(`KeyboardParakeetKillGuard.swift`, `KeyboardParakeetSettings.swift`): these numbers are from one phone with 8 GB.

### Wider comparison (R4a1, 2026-12-28)

20 FLEURS dev clips (google/fleurs, CC-BY 4.0): 10 en_us and 10 de_de, distinct sentences, 4–20 s, read speech. Run on
an iPhone 15 Pro, iOS 27, inside the app (not the keyboard), with the same Ribbon 1 files and load code as the keyboard
spike, and Apple SpeechTranscriber preset `.transcription`. WER = (substitutions + insertions + deletions) / reference
words, case and punctuation ignored.

| Language | Reference words (audio) | Ribbon 1 WER | Apple WER | Ribbon 1 time | Apple time |
|---|---|---|---|---|---|
| English | 175 (80 s) | 5.1% (9 errors) | 8.6% (15) | 0.8 s | 2.0 s |
| German | 191 (102 s) | 3.1% (6) | 3.1% (6) | 0.9 s | 2.1 s |

Times are the totals for the 10 clips of each language. Second count, where the same word written another way is not an
error (digits vs number words, "you're" vs "you are", chillies/chilies):

| Language | Ribbon 1 | Apple |
|---|---|---|
| English | 4.6% (8/175) | 6.3% (11/175) |
| German | 2.6% (5/191) | 1.6% (3/191) |

Apple writes numbers as digits ("2 Stunden", "1000s of miles"). On one German clip Apple's final results, joined, ended
"Ergebnis.nis.", and on another it put a stray full stop mid-sentence. Ribbon wrote "Did-Nat-Finish" for "Did not
Finish". Both heard "Javanese" as "Japanese", and both wrote "können" for "könnten". One German reference has a typo
("aufzuhaltem"), which counts as one error against each engine.

**Reading:** Ribbon 1 is better in English and about even in German. The sample is small (one word is about half a
point), so it does not overturn "Use Ribbon 1". Data: `journal/2026-12-28-R4-keyboard-recording/log-9-fleurs-compare.txt`
(all transcripts), `fleurs-refs.tsv` (references) and `spike/score.py` (scoring), in the same folder. What was not
tested is in `journal/2026-12-28-R4a1-speech-compare/README.md`.

## Apple's speech while Ribbon 1 loads (B13a, 2026-12-29)

The first load of Ribbon 1 after each build takes about 11 to 12 s, and a take that ended before it waited for it: the
keyboard hung at "Getting ready for the first time…". Now such a take goes to Apple's SpeechTranscriber, when its files for
the language are on the iPhone, and Ribbon 1 goes on loading for the next take. The keyboard never downloads. Logs, script
and pictures: `journal/2026-12-29-B13a-apple-speech-while-loading/` (`README.md`).

**Timings** on the Test iPhone (iPhone 15 Pro, iOS 27), app closed, fresh install, Notes, Raw, Auto-detect, English iPhone,
one 3.9 s take (`before.txt`, `after.txt`):

| | Before (main) | After |
|---|---|---|
| Done | 11:32:14.99 | 12:18:02.44 |
| Text in the field | 6.4 s after Done, 6.28 s of it waiting for the load; empty at 1.9 s, "Getting ready for the first time…" on screen | about 2 s after Done |
| Who transcribed | Ribbon 1, after its load | Apple: 3.9 s of speech in 0.34 s, sure 0.97 |
| Ribbon 1 load | 11.16 s, done 6.1 s after Done | 11.49 s, done 6.5 s after Done |
| Next take, Ribbon 1 | 11.8 s of speech in 0.15 s | 11.8 s of speech in 0.39 s |

Keyboard memory during Apple's take: 101 MB, 76 MB free.

**Said, Raw and Polished.** `said.txt` spoken by piper-tts, with 1.3 s of quiet after each line. One 29 s take, Apple only
with Ribbon 1 held back (0.43 s, sure 0.84), and Ribbon 1's transcript of the same speech for comparison
(`polished-ribbon.txt`):

| | Text |
|---|---|
| Said | The train leaves at seven forty five from platform twelve. I talked to Maria about the garden project, and it costs three thousand dollars. Um, so I think we should, uh, meet on Tuesday, no wait, on Wednesday at three. And, um, please bring the, the final report with you. |
| Raw (Apple) | The train leaves at 745 from platform 12. I talk to Maria about them. Garden project, and it costs $3000. Um, so I think we should. Ah, meet on Tuesday, no wait, on Wednesday at 3. And, um, please bring the the final report with you. |
| Polished (Apple) | The train leaves at 7:45 from platform 12. I talk to Maria about the garden project, and it costs $3,000. I think we should meet on Tuesday, no, on Wednesday at 3. Please bring the final report with you. |
| Polished (Ribbon 1) | The train leaves at 7:45 from platform twelve. I talked to Maria about the Garden project, and it costs three thousand dollars. I think we should meet on Tuesday, on Wednesday at 3. Please bring the final report with you. |

Cleanup copes with Apple's text. It fixes "745", joins the sentence a stray full stop had cut, and drops the fillers and the
doubled "the". The self-correction is only half resolved: both Polished texts keep "Tuesday" beside "Wednesday", and Apple's
keeps "no". One wrong word stays ("talk" for "talked"). Raw keeps the stray full stops and the digits.

**Wrong language.** German speech, Auto-detect, English iPhone. Apple heard English ("Getzug, fer tung sieben ür fümenfürt
sich…"), sure 0.45 on the 3.8 s take in `after-german.txt`, and 0.39 on a longer one (its log is not kept), against 0.97 and
0.84 for English. Without a limit Apple's text would have been used. With the 0.6 limit the German take waited 6.22 s for
Ribbon 1 and came out right: "Der Zug fährt um sieben Uhr fünfundvierzig von Gleis zwölf ab."

**Installed or not.** `AssetInventory.status` says `supported`, not `installed`, for English on this iPhone, although the
files are there and work: another app or iOS downloaded them. So the keyboard asks `SpeechTranscriber.installedLocales`
instead (`KeyboardAppleSpeech.locale(for:)`). R4's log-5 shows the same. The row in Settings (B13c) asks
`installedLocales` too, the same question as the keyboard, and not `status`.

**Downloading them (B13c, 2026-12-30).** On the iPhone 15 Pro, iOS 27: French took about 15 s after the tap (05:10:10 to
05:10:25), Italian about 14 s (05:24:58 to 05:25:12). The files are per language, not region: asking for Italian (Italy)
made Italian (Switzerland) installed as well. They stay on the iPhone after the app is removed (French was still
installed for a fresh install 10 minutes later). The dictation keyboard, another process, can use what the app
downloaded: a French take with Ribbon 1 held back, 17.3 s in 0.53 s, sure 0.97, text right.

**Do Apple's transcripts upset our cleanup?** Not in this one sample: Polished from Apple's text came out about as well as
from Ribbon 1's, and the self-correction was half resolved from both. They take the same Text pass, Word list and cleanup.

Not verified here: speech through the microphone (the takes were played from files), an iPhone without the files, noisy or
accented speech, other languages, other iPhones and iOS 26, the iPhone 18 Pro. See the journal's `README.md`.

## Polished with the app closed

**Text Edit does not fit.** Text Edit 0.8B Q8 with the smallest settings tried (context 1024, batch 64), on the CPU
and on the GPU: it loads, takes the keyboard to 169–174 of 176 MB, and iOS kills the keyboard before the first
reply. 2B is bigger and was not tried in the keyboard.

**Apple's Foundation Models fits** (availability `available`; the keyboard grew by 2–7 MB). With the app's full
cleanup prompt (`CleanupPrompt.remote`, the one a general model gets): 1.3–1.6 s per sentence, measured only after
five earlier calls. The first call of a run took 3.0 s and 3.7 s (short prompt), so the build should warm the model
when the take starts. A short home-made prompt cleaned much worse, so use the full one.

| Said | Apple's model (full prompt) | Text Edit 2B (app) |
|---|---|---|
| um so I think we should uh meet on Tuesday no wait Wednesday at three pm to go over the budget | We should meet on Wednesday at 3:00 PM to go over the budget. | I think we should meet on Wednesday at 3 PM to go over the budget. |
| hey can you send me the the report when you get a chance i need it before friday thanks | Can you send me the report before Friday? | Hey, can you send me the report when you get a chance? I need it before Friday. Thanks. |
| what time does the pharmacy close tonight | What time does the pharmacy close tonight? | What time does the pharmacy close tonight? |
| …login page it like times out… you know thirty seconds… raise that to two minutes | Okay, so the main problem is that the login page times out after thirty seconds, and we should probably raise that to two minutes. | Okay, so the main problem is that the login page times out after 30 seconds and we should probably raise that to two minutes. |
| remind me to buy milk eggs and bread oh and also scratch the bread we have some | Remind me to buy milk, eggs, and bread. Also, scratch the bread. | Remind me to buy milk, eggs and bread. Oh, and also, scratch the bread, we have some. |

Apple's model cuts more of the speaker's words ("I think", "Hey … when you get a chance", "thanks", "we have
some"). Text Edit keeps them.

**Handing over to the app** works and gives Text Edit 2B's text. The app had the URL 0.40–0.49 s after the tap.
With the app not running: model loaded in 0.18 s, prompt prefilled in 0.63 s, first sentence cleaned about 2.4 s
after the tap (about 14.4 s the first time after an install). But the app comes to the front and the person has to be sent
back, as today. The return trip was not timed here.

### Recommendation

Clean with Apple's model in the keyboard. Raw only when it fails or is unavailable (no Apple Intelligence, language
not supported), as the hard rule says. The other choice (open the app for Text Edit) is a real trade-off, so the
person decides: a setting, "With the app closed" in Settings > Cleanup, with Apple's model in the keyboard as the
default (F40) and "Open the app" as the other choice (F41). Until the person picks, an iPhone without Apple
Intelligence uses "Open the app" when a Text Edit model is downloaded, since the keyboard could only insert raw text there.

## Never lose a dictation

The spike appends each chunk to a wav in the App Group and rewrites the header every time, so the file is whole
whenever the keyboard stops.

| What happened while recording | Result | Kept on disk |
|---|---|---|
| Home button (keyboard hidden) | microphone muted as the keyboard went, keyboard then suspended | 1.98 s: about 1 s of speech, then about 1 s of silence recorded after the hide |
| Switching to another app | muted the same way, but the keyboard was **not** suspended: silence kept arriving, and on the next showing Hex's code reopened the microphone | the old take grew to 35.5 s, with muted time and audio from after the return, until the next Rec |
| Clock timer ringing (stand-in for a call) | context `interrupted`, then `suspended`, then `running`; Hex's code reopened the microphone 3 s later and reported success, **but no more audio arrived** (26 s of chunks, then none for 20 s) | 25.98 s, everything up to the alarm |

(Durations are `ffprobe` of the wav pulled from the App Group; the switch is from the chunk count in `log-4`.)
So the build must **stop the take on hide** itself; left alone it records on after the person returns.

So: **do not rely on resuming.** On hide, or on a `mute`/`interrupted` state, end the take, keep the file, and
transcribe it: at once if the keyboard is still up, else the next time it opens (Hex's
`KeyboardInterruptedRecording`, kept 24 h). The alarm result is one run. A real phone call was not tried.

## Spec lines that change

In "Calls made after review", replace the **Session model** bullet with:

> **Keyboard dictation (Hex-style).** On iOS 26 and later, with the microphone allowed, the keyboard dictates by
> itself with the app closed: a hidden `WKWebView` records, Ribbon 1 transcribes in the keyboard, and Polished is
> cleaned by Apple's Foundation Models with the app's cleanup prompt, the default. The audio is written to the App Group as
> it comes; a hide or interruption ends the take and it is transcribed, at once or when the keyboard next opens. A take
> that a closed keyboard ended is inserted by the next keyboard if that comes within 30 s of the take's end; later it goes
> to Recent, and after 24 h it stays there as a kept recording. With "Open the app" picked (Settings > Cleanup > "With the
> app closed"), the keyboard saves the raw transcript and opens the app for a take the person just ended with Done (or the
> 5 minute limit), and the app cleans it with Text Edit; other takes are cleaned in the keyboard. With the person's own
> cleanup server set, Polished opens the app for the whole dictation, whatever that setting. A live session still records
> and cleans in the app (Text Edit). The keyboard opens the app, as before, on iOS 18–25, without the microphone
> permission, or when there is too little memory. If cleanup fails or is unavailable, the raw transcript is inserted with
> a hint.

The speed target (Polished adds at most ~2 s) holds for a warm Apple model at 1.3–1.6 s a sentence; a first call
is over it, unless warmed early.

## What the code we reuse does

- Hex runs Parakeet Ultra (a v3 derivative) in its keyboard: preprocessor on the CPU, the rest on CPU and Neural
  Engine, 90 s at most, a memory gate and a guard that sets the model aside after two loads that killed the keyboard
  (`KeyboardParakeet.swift`, `KeyboardParakeetKillGuard.swift`). Its keyboard cleans with rules only; its Apple
  Intelligence cleanup runs in its app.
- Upstream OpenWhispr's `KeyboardParakeetTranscriber.swift` already lists Ribbon 1 as a keyboard model, and its
  `KeyboardAppleCleanupRunner.swift` cleans with Apple's model in the keyboard, falling back to the raw text.
  Its `WebAudioCapture.swift` resamples to 16 kHz in the page and ends the take on an interruption.

## Build tasks

Built: F38 recording (with the spec lines above), F39 Ribbon 1 in the keyboard, F40 cleanup with Apple's model, F41 the
setting "With the app closed" to open the app for Text Edit instead. R4a1, the wider speech comparison, is done: see Speech to text inside the keyboard. Copy from Hex with its MIT header and a `NOTICE` line: `KeyboardWebCapture.swift`,
`KeyboardLocalDictation.swift` (parts), `KeyboardInterruptedRecording.swift`, `KeyboardParakeetKillGuard.swift`,
`KeyboardParakeetSettings.swift`; upstream OpenWhispr's `KeyboardAppleCleanupRunner.swift` for the model call.
