# OpenWhispr Local

An unofficial, account-free iPhone dictation keyboard derived from [OpenWhispr](https://github.com/OpenWhispr/openwhispr)'s
mobile app. Speech recognition (Ribbon 1) and cleanup (OpenWhispr Text Edit) run on the phone; you can optionally
point either at your own OpenAI-compatible server (LM Studio, Ollama, whisper.cpp) over Tailscale or LAN.

No accounts, no telemetry, no analytics. The only network traffic is the model downloads you start and the servers
you configure.

**Not affiliated with OpenWhispr or Gizmo Labs.** Work in progress; see `docs/superpowers/specs/` for the design.

License: MIT (see `LICENSE`, and `NOTICE` for upstream's).
