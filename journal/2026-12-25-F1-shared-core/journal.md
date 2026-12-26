# 2026-12-25 F1: shared core

The iOS app and keyboard now share a core in `ios/Sources/Core`. It builds and tests on Linux. It is compiled into
both targets.

## What was done

- Core parts:
  - Settings, kept in the App Group's defaults.
  - The cleanup prompt, and the cutting of long transcripts into parts.
  - The remote client for a cleanup or transcription server.
  - The dictation pipeline, which falls back to the raw transcript.
  - The messages between the keyboard and the app.
- Tests: `ios/tests/CoreTests.swift`, run on Linux by `ios/check.sh` with `tests/Harness.swift`.
- Telemetry check: `tools/no-telemetry.sh`. `tools/check.sh` runs it first.

## How the port was checked

- The cutting and joining code was run against upstream's own TypeScript on 4,000 random texts. The texts mixed
  scripts and emoji, and used small limits. There were 0 differences. That script is not in the repo.
- The default prompt's sha256 is `d11806c0...`, the one upstream's test pins. `CoreTests` also pins its length,
  2,287 bytes.
- The chat template was read out of the 2B GGUF file's header. It matches what `CleanupPrompt.rendered` writes with
  thinking off.

## What failed

- The connect-timeout test took 60 s instead of 1 s. On Linux, URLSession ignores `URLRequest.timeoutInterval`
  (see `ios/README.md`, Gotchas). The fix is a hard deadline, `withDeadline`, around each request.

- The spec review found cases the first tests missed. Each is fixed and has a test:
  - A cancelled dictation counted as a failed model load, and moved the session to the smaller model.
  - A model that takes over 30 s to load did not step down. Now that dictation gets the raw text and the next one
    uses the smaller model.
  - After a memory warning during loading, a later warning did not unload the model.
  - A long transcript whose parts all came back empty counted as cleaned.
  - When the transcription server hears nothing, the phone now listens too.
  - An address typed without a scheme uses plain http only for a bare name, an IP address, or a home or Tailscale
    name. Before, any address with a port did, which could send an API key unencrypted.

## Decisions

- A server is first asked for `/v1/models` with a 3 s limit. Any answer counts as reachable, so a slow model is not
  taken for a dead server.
- The default prompt depends on the model:
  - Upstream's one-line trained prompt for Text Edit, on the phone or on a server.
  - Upstream's long prompt for any other server model.
  - A custom prompt replaces both.
- The long prompt is the one Settings shows. The assistant name in it is upstream's default, OpenWhispr.
- Servers are asked not to think, with the same fields OpenWhispr desktop sends. The code sends them to every server,
  not only LAN ones. A 400 or 422 answer makes the client ask again without those fields.
- A transcription server gets the model `whisper-1`. The task lists no model setting for it.
- Polished is the default mode.
- Text Edit 4B is in the catalogue as an option, because the spec offers it.
- A memory warning with no smaller model downloaded unloads the model, and keeps the size. The model loads again for
  the next dictation.
- When a transcript has more than one part, a part that comes back empty keeps its raw words. If the whole cleanup
  is empty, the raw transcript is used, as upstream does.
- API keys are in the App Group's UserDefaults, as the task says. They are not in the Keychain.

## Left to other tasks

- Output guards: F10.
- Message freshness and heartbeat: F7.
- Keeping results until they are inserted: F9.

## Not verified

- Darwin notifications, and the App Group between the real app and keyboard. They exist only on iOS. The code is
  compiled for iOS here. F2 and F3 use them first.
- A real cleanup or transcription server. The tests use stand-ins. The timeout test uses a real socket.
