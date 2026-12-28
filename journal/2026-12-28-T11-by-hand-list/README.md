# T11: the "Try these by hand" list has 7 checks

The runner's "Try these by hand" list had 12 checks when it was read: 11 when T11 was filed, and F16 landed and added one.
F26b added a 13th on the way. It now has 7, under the limit of 10. The runner has no command to edit single checks, so its notes file
(`.runner/outcome/by-hand.json`, not in git) was edited by hand, as in T7. The runner shows the shorter list only after
T11 lands.

## What became of each check

| Check (shortened) | Now | Why |
|---|---|---|
| F13 real URL, email and name fields | Dropped | Run here: spaces and capitals are right. One "?" is missing, most likely not heard (below). |
| F6 summary by a cleanup server from the phone | Dropped | Run here, passed. |
| F16 memory warning and damaged Ribbon 1 | Memory warning half run here, passed; damaged half filed as T13 | The damaged half could not run here: the file is in the App Group, which nothing on this machine can delete from. A person cannot do it by hand either. |
| B1 real phone call | Merged into F8 | The same check. |
| F28 speed of Text Edit 4B on a 12 GB iPhone | Merged into T1 (iPhone 18 Pro) | That iPhone has the 12 GB. |
| T1 "iPhone 18 Pro" | Kept, reworded | Still the finished app on an iPhone 18 Pro. |
| F8 real phone call and Siri | Kept, reworded | Still a dictation and a meeting recording, with a real phone call and with Siri. |
| T3 Reddit and Product Hunt opinions | Kept | The sites block this machine. |
| F2 speech into the real microphone | Kept | Nobody speaks at the test iPhone. |
| F3 globe key | Kept | Needs an iPhone with a Home button; the test iPhone has none. |
| F14 swipe on the Swipe screen | Kept | WebDriverAgent's swipes do not reach iOS's gesture. F14 tried 5 times; not tried again. |
| F26a VoiceOver by ear | Kept, reworded | A check by ear. |
| F26b "Processing" said by VoiceOver | Merged into F26a | The same check, one word more. |

## Checks run on the test iPhone

The test iPhone (iPhone 15 Pro, iOS 27.0.1), 2026-12-28. `run.sh` in this folder starts `server.py`: a page with
the fields, and a cleanup server that needs a key and passes requests to Ollama (qwen2.5:14b). It exposes the server
over https with Tailscale for that run only, then runs `tools/device-test.sh --then phone-checks.sh`. Results are in
`phone-checks.jpg`.

- **Test button.** "Works, in 7.8 s".
- **Summary.** A meeting of 49.8 s (the bundled sample wav, repeating), with no summary model on the phone:
  "summary by qwen2.5:14b in 4.4 s: 8 key points, 3 decisions, 3 action items".
- **Two Raw dictations in a row in Safari fields**, values as the page's own script saw them:
  - Email and URL field: the text as it is, with no space between the two ("...difference?Diff means..."), as designed.
  - Name field (autocapitalize words): "Diff Means Comparing ... Between? Diff Means ...", a capital at each word, one
    space.
  - Plain field: one space, sentence capitals.
  - In the name field the last value the page reported lacks the final "?"; the screenshot agrees. The other fields
    have it. `InsertionFormatter`, read for this, keeps every character there and only
    changes capitals. That dictation was also the longest cut of the wav (9.3 s, the others 9.1 to 9.2 s), so the speech
    model most likely heard an unfinished sentence. The app's log has no text, so this is not proven.
- **Memory warning** (`f16-again.sh`, which runs F16's `iphone.sh`; excerpt in `memory-warning-log.txt`):
  - An idle warning dropped Text Edit 0.8B and Ribbon 1 (memory 326 MB to 179 MB).
  - A dictation 30 s later gave the raw text 0.50 s after stop ("Cleanup failed. Inserted the raw text."). One after
    the minute was polished again (0.88 s).
  - A warning while recording: the whole 16.9 s recording was kept and inserted raw.

## Failed on the way

- Run 1: the Cleanup server row is now below the end of the screen; the script scrolls.
- Run 2: the iPhone was not on Tailscale ("hostname could not be found"). It is on demand: opening the Tailscale app
  connects it. No setting was changed.
- Run 3: WebDriverAgent died while the keyboard typed, before these checks.
- Run 4: it dropped one connection. Now what only looks (wait, text, seen) is asked once more. Run 5 and F16's script
  got through. Both of F16's earlier runs ended the same way, so the retry may be worth having in `tools/wda.py` (a
  hint for T9).

## State

The passed run removed the app, the keyboard and their data from the test iPhone. The Tailscale entry on port 8799 was
removed.

## Not verified

- The 7 kept checks.
- The damaged Ribbon 1 (T13).
- A page's real sign-up form, or the URL, email and name fields of native apps (only a test page in Safari was used).
- Polished in those fields.
- That the runner shows the shortened list. It does so only after T11 lands.
