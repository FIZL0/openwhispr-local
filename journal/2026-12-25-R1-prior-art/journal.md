# R1 prior-art survey

## Did
- Shallow-cloned Hex, VoiceInk, Handy, FluidAudio, upstream OpenWhispr (`openwhispr-mobile/`) and, via `gh search`, five
  iOS dictation keyboards (Dictus, ThumbFree, KeyVox, VivaDicta, a no-keyboard AGPL app) into the scratchpad.
- Read upstream's handoff, heartbeat, audio session, no-speech check, cleanup guards and memory code myself; three
  subagents covered Wispr Flow (web), the GitHub iOS keyboards + FluidAudio, and Hex/VoiceInk/Handy.
- Wrote `docs/research/prior-art.md` (ranked list, per-repo files, Wispr Flow section, risks).
- Filed F7-F16 (normal) and F17-F19, R2 (later) with files and `--after`.

## Tried that failed
- Nothing failed. The `plan add` text took several tries to keep one plain command each; none were refused.

## Not verified
- Wispr Flow: vendor docs only, no teardown or device test; how it finds the host app is *inferred*.
- Dictus, ThumbFree, KeyVox, VivaDicta: read, not built or run; KeyVox's AudioUnit-extension memory claim and star
  counts are from the subagent and `gh search`, unchecked.
- Line numbers in upstream `AppGroupStorageModule.swift` are from the shallow clone of 2026-12-25 and drift.
- Licences of Dictus, VivaDicta, KeyVox (MIT) and ThumbFree (Apache-2.0) checked from their LICENSE headers only; the AGPL repo's licence is from `gh search`.
- Start latency: no source publishes it; not measured.
- Spec review (fresh subagent) found wording errors, fixed in the doc; plan tasks live in the plan repo, not this diff.
