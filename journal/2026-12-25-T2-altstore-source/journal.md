# 2026-12-25 T2: AltStore source

The source works and serves a build. It does not yet rebuild by itself, because the installed agent-runner 0.142.2 has
no `[hooks] idle`. Its code has no such hook, and `agent-runner settings` shows the key as None. comeover's journal C2
found the same and used `auto_release` instead.

## What was done

- The script is adapted from comeover's `tools/altstore.sh`:
  - It builds the `--unsigned` IPA (the test app) and publishes it.
  - Ports 8794 and 8795, and its own unit (`openwhispr-local-altstore`).
  - No Taildrop and no "notify:" line. It tells nobody.
  - It exits 0 when nothing is new (comeover exits 1).
  - The toolchain defaults are in the script, so no env file is needed.
  - Release notes survive a last-published commit that is not in history.
  - Entitlements and privacy texts for AltStore's `appPermissions` are read from `ios/Bundle/*.entitlements` and from
    the IPA, not typed by hand.
  - It keeps the last 5 builds.
- `ios/icon` did not exist, so I drew an icon: a waveform ending in a text cursor, not OpenWhispr's logo. It is only
  the source's icon. `ios/build.sh` does not put it in the app yet (follow-up).
- Checks run:
  - The script published 0.1.50 (build 50).
  - Over the tailnet URL, `apps.json`, the icon (200, image/png) and the IPA were fetched. The IPA is byte-identical
    to the build (7631968 bytes).
  - `tailscale` lists the port as tailnet only. The server listens on 127.0.0.1 only.
  - A second run said "nothing to do" and exited 0.
  - comeover's source on 8793 still answers.
- The build number is the commit count, so plan-only commits also give a new build.

## Not verified

- The idle hook firing (see the top of this file).
- AltStore itself reading the source and installing from it. Not tried on the Test iPhone. T5 covers the finished app.
