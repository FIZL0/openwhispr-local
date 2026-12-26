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
- LATE-RESULT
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
- A download over mobile data.
- An iPhone 18 Pro.

## Simulator

SIMULATOR-RESULT

## Pictures

Pictures from the Test iPhone are in this folder.
