# T7: the "Try these by hand" list has 5 checks

The runner's "Try these by hand" list had 13 checks when it was read: 11 when T7 was filed, and F5 added 2. It now has
5, under the limit of 10. The runner has no command to edit single checks, so its notes file
(`.runner/outcome/by-hand.json`, not in git) was edited by hand. The runner shows the shorter list only after T7 lands.

## What became of each check

| Check (shortened) | Now | Why |
|---|---|---|
| T2 "AltStore reading the source and installing" | Dropped | Stale: C1 retired this project's source. |
| T1 "AltStore install and speed on an iPhone 18 Pro" and F5 "the iPhone 18 Pro" | Kept as T1, reworded | The same check. Now: the finished app on an iPhone 18 Pro, no AltStore (C1). |
| F11 "real speech with voice scores" | Dropped | F2's phone run covers it. Its app log says "voice model", and 16.7 s of speech was kept of a 16.9 s recording. That recording was the bundled wav, not a microphone. |
| F12 "speed of the text pass and spoken marks" | Dropped | Run here, passed. |
| F4 "Test button against a server" | Dropped | Run here, passed. |
| F15 "keyboard states on the test iPhone" | Dropped | F15a does it. It was running when this was written and was not finished. |
| F2 "phone call or Siri", F8 "real phone call and Siri", F5 "real phone call" | Kept as F8, reworded | One check. Now it covers a dictation and a meeting recording, with a real phone call and with Siri. |
| F2 "speech into the real microphone" | Kept | Nobody speaks at the test iPhone. |
| F3 "globe key" | Kept | The Simulator was considered, but its presets have no iPhone with a Home button (only 18 Pro, 18 Pro Max and Duo). |
| T3 "Reddit and Product Hunt opinions" | Kept | The sites block this machine. |

## Checks run on the test iPhone

The test iPhone (iPhone 15 Pro, iOS 27), 2026-12-26. One run of `tools/device-test.sh` with `phone-checks.sh` in this
folder. It passed the first time. The run removed the test app and its data from the test iPhone.

1. **Cleanup server Test button.** A small test server on this desktop needs a key and passes requests to Ollama
   (qwen2.5:14b). The phone reached it over https through Tailscale, because the desktop's firewall blocks plain Wi-Fi
   access. Wrong key: "The server refused the API key." Right key: "Works, in 26.4 s. It cleaned up a test sentence:
   "This is a small test of the server."" Most of the 26.4 s was probably Ollama loading the model (not measured). The
   server and the Tailscale address were removed at the end of the test.
2. **Spoken marks, Raw, language Auto-detect.** A computer voice (Piper, en_US ryan) said: "How are you question mark new
   line please bring milk comma eggs and bread exclamation mark new paragraph um I will see you at noon full stop".
   Inserted: "How are you? Please bring milk, eggs and bread!  Um I will see you at noon." The field is single-line, so
   the line breaks appear as spaces (one after "you?", two after "bread!"). "Um" stays with Auto-detect, by design
   (F12). The text came 0.40 s after stop: the speech gate took 0.28 s, and transcribing plus the text pass took 0.12 s.

The kept phone checks are for the finished app, which T5 hands over. They do not ask anyone to try a build now.

## Not verified

- Plain http over Wi-Fi to a server on the same network (only https through Tailscale). The Transcription server's
  Test button from the phone.
- A human voice saying the marks, and the line breaks in a multi-line field.
- The five kept checks.
- That the runner shows the shortened list. It does so only after T7 lands.
