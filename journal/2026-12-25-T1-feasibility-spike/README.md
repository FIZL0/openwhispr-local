# 2026-12-25 T1: feasibility spike

Task T1 is the "First task: feasibility spike" in `docs/superpowers/specs/2026-12-25-openwhispr-local-design.md`.
The goal was to show that the Linux build makes an IPA with an app and a keyboard appex (`PlugIns/*.appex`), that
the app links FluidAudio and llama.cpp (the keyboard links neither: see Decisions), and that ld64.lld makes a
binary that loads and uses Metal on the phone.
The build and the numbers are in `ios/README.md`.

## What I did

- Wrote `ios/build.sh`, modelled on comeover's, plus `ios/check.sh` and `ios/tests/bundle_check.py`.
- Wrote the spike app (`ios/Sources/App`) and the keyboard (`ios/Sources/Keyboard`).
- Pinned FluidAudio 0.18.5 (upstream's revision, with the Ribbon patch) and the llama.cpp b13714 xcframework
  (ios-arm64 slice). Both link into the app.
- `ios/build.sh --unsigned` writes `ios/build/OpenWhisprLocal-unsigned.ipa` (7.3 MB). `unzip -l` shows
  `Payload/OpenWhisprLocal.app/PlugIns/OpenWhisprLocalKeyboard.appex/OpenWhisprLocalKeyboard` and
  `Payload/OpenWhisprLocal.app/Frameworks/llama.framework/llama`. `rcodesign print-signature-info` shows each
  binary's App Group entitlement.
- Installed it on the iPhone 15 Pro rig and ran both tests there. The numbers are in `ios/README.md`,
  "Results so far".
- Screenshots: [15pro-test-ribbon.png](15pro-test-ribbon.png), [15pro-test-cleanup.png](15pro-test-cleanup.png),
  [15pro-keyboard-registered.png](15pro-keyboard-registered.png).

## What failed on the way

1. FluidAudio's first compile: `package` access needs `-package-name`. Excluding `TTS/` broke `ModelNames.swift`,
   which references PocketTts types. The fix was to compile all files without `-D TTS`.
2. `llama_model_params.use_mmap` no longer exists at b13714. `load_mode` replaces it.
3. The first launch on the 15 Pro was killed by the watchdog (0x8BADF00D). `llama_print_system_info` in the view
   body started the Metal backend on the main thread. The embedded shader compile took over 10 s. The fix was to
   move it to a detached task and time it.
4. Prompt speed first showed 12,921 tokens/s. Metal decodes asynchronously, so the prompt's time showed up in the
   first generated token. The fix was `llama_synchronize`. The real figure is 351 tokens/s.
5. The rig's lock vanished twice mid-test. The first time, another runner's release freed it, since it used the
   same slot name. The second time, the rig's tidy closed the app and locked the phone. Relocking without
   `AGENT_SLOT` fixed it.

## Decisions

- FluidAudio 0.18.5, not the latest 0.18.8. Upstream verified Ribbon 1 on that revision with this patch.
- llama.cpp's prebuilt xcframework, not a clang and CMake build. It already has Metal and qwen35, it links with
  lld, and it needs no build time.
- The keyboard links neither library. The spec makes the keyboard a remote control, and the app runs the models.
- Sources are laid out as `ios/Sources/{App,Keyboard,Shared}`, so F1's `ios/Sources/Core` drops in. `build.sh`
  compiles `Sources/Core` into both targets once it exists.
- The sample wav comes from the FluidAudio tarball at build time, so the repo holds no binary audio.
- Ad hoc signing with entitlements, via rcodesign, because AltStore reads the entitlements to register the App
  Group.
- The device RAM is shown on screen, so the person's report includes it.

## Not verified

- The person's iPhone 18 Pro numbers and the AltStore install. Both need their phone and Apple ID, so I asked.
- The keyboard opening and inserting text. It is registered on the 15 Pro, but not enabled or opened there, to
  leave the rig's keyboard list as it was.
- App Group sharing between the app and the keyboard after AltStore signing. The rig's profile has no App Group.
- The AltStore renamed-group lookup (`ALTAppGroups`) on a real AltStore install.
- iOS 17 devices. Only iOS 27 was tested.
- Memory with Ribbon and Text Edit loaded together.
