# Settings and model downloads: downloads survive pauses, restarts and other apps on the Test iPhone

## What I did

Added Settings to the test app: the Dictation keyboard setup, the models, language, Raw or Polished mode, the
cleanup prompt, the Word list, your own servers and About. Models download in the background, in parts, and go on
after a pause, a restart or another app in front. Each file is checked against its sha256 before it is used.

## Result

On the Test iPhone, 2026-12-26:

- Text Edit 0.8B, paused at 124 MB: 83.9 MB were kept. After an app restart it was still paused there, and Resume went
  on from there.
- The app was closed with 135 MB of Ribbon 1 here. Reopened, it had 203.9 MB and was still downloading.
- Text Edit 2B went on with another app in front: 756 MB after about 100 s. It finished.
- Text Edit 0.8B, with the app in the background for 4 minutes and then closed: reopened, it counted the parts that had
  come in and finished with no tap.
- Text Edit 2B, paused after 30 s in the background with every part under way: 440 MB before, 464 MB after, so nothing
  was lost. Paused again at 985 MB, the app restarted: still paused at 985 MB. Resume finished it.
- Text Edit 0.8B was deleted, and Text Edit 2B was then in use.
- The folder listing showed Ribbon 1, the voice detector and the GGUF.
- Test Ribbon and Test cleanup then ran on the downloaded files, without downloading again. Load took 12.0 s for
  Ribbon and 0.23 s for cleanup.

## What failed on the way

1. Parts all ran at once. `httpMaximumConnectionsPerHost` does not limit a background session over HTTP/2. A pause at
   158 MB kept only 6.5 MB, because the parts still under way were lost. The first run showed it. Now at most 4 parts
   run while the app is open.
2. Parts that landed while the app was suspended or closed were not counted at first. iOS reports them only after
   `getAllTasks` answers, so a part whose task is unknown now still counts. The first run showed it: Text Edit 2B was
   all here, and the screen said 0 KB until the next start.
3. The review found that Pause still threw away the parts under way, all of them after a while in the background. Now
   iOS holds those parts (`suspend`), also over a restart of the app.
4. The review also found: a download that is all here but whose last join was cut off was thrown away as damaged (a test
   covers it now); retries were counted for the whole model, not for each part; the main thread waited for the download
   queue when the app went to the background; a stop between putting Ribbon 1 in place and deleting its zip left the
   zip.

## Decisions

- Summary models are Qwen 3.5 instruct models, in the same three tiers as the cleanup models.
- The 4B rows are hidden under 11 GiB of memory, because the 4B model needs that much to run.
- The settings keys now start with `owl.`, as docs/device-testing.md asks. F2 makes the same change.
- The first screen is still the test app's. F25 replaces it.
- A plain-http server needs NSAppTransportSecurity in App-Info.plist. F2 adds it. It was set without a commit for
  these tests.
- Resume data is not used. Each part is already a Range request, and iOS resuming with a Range of its own could
  fetch the wrong bytes.

## Not verified

- A server on the network, reached from the Test iPhone. This desktop's firewall blocks the phone. The message for an
  unreachable server was seen on the phone.
- The 4B models and the Summary models: not downloaded or run. Their sizes and hashes come from Hugging Face's file
  list.
- A real transcription server.
- A download over mobile data.
- An iPhone 18 Pro.

## Simulator

iPhone 18 Pro, iOS 27.2, light mode: Settings, Models (with the 4B rows, as it reports 31 GB of memory), Keyboard,
Language, Word list, both servers and About. Nothing is cut off. The Test buttons went to a small test server on this
desktop that wants a key and passes cleanup on to Ollama:

- Cleanup: no key and a wrong key each gave their own message. With the right key it showed the cleaned sentence
  (7.2 s, the model's first load).
- Transcription: the server got the test recording and the model name whisper-1. Its answer was made up: there is no
  speech server here.
- iOS offered to save the API key as a password. Fixed with the content type of a one-time code.

## Pictures

`iphone-downloads.png`, `iphone-screens.png` and `simulator.png`, in this folder.
