# OpenWhispr Local

An unofficial, account-free iPhone dictation keyboard derived from [OpenWhispr](https://github.com/OpenWhispr/openwhispr)'s
mobile app. Speech recognition (Ribbon 1) and cleanup (OpenWhispr Text Edit) run on the phone; you can optionally
point either at your own OpenAI-compatible server (LM Studio, Ollama, whisper.cpp) over Tailscale or LAN.

No accounts, no telemetry, no analytics. The only network traffic is the model downloads you start and the servers
you configure.

**Not affiliated with OpenWhispr or Gizmo Labs.** Work in progress; see `docs/superpowers/specs/` for the design.

The dictation keyboard's layout and dots come from [Hex](https://github.com/anomalyco/hex) by Christopher Langton
(MIT License). Its default is the dictate bar only. A setting, "Full keyboard", off by default, adds Hex's letter keys,
autocorrect, suggestions, swipe typing and emoji. Its keys come in eight languages: English, Norwegian (Bokmål),
Spanish, German, Italian, French, Portuguese and Polish. The home screen has the look of Hex's iPhone app too.
This project is not affiliated with Hex either.

License: MIT (see `LICENSE`, and `NOTICE` for upstream's).
