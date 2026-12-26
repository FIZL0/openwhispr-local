# C1: retired the project's own AltStore source

## What I did

- Deleted `tools/altstore.sh` and the `[hooks] idle` setting in `runner.toml`.
- On this machine: stopped and disabled the user unit `openwhispr-local-altstore`, removed its unit file, reloaded
  systemd, and ran `tailscale serve --https=8795 off`.
- `tools/check.sh` passes. Outside `plan/` and `journal/`, nothing names the deleted script.
- Spec review skipped: under 200 changed lines and no long-form brief.
- `docs/SETUP.md`: replaced the "AltStore source (T2)" section with "Shared app source (ipa-source)". It says the
  finished app is sent with `ipa-send`, what its first send sets up, how to remove the 8797 entry, and why. Added a
  "Retired (C1)" note for a machine that still has the old setup.
- `docs/superpowers/specs/2026-12-25-openwhispr-local-design.md`: the "Released two ways" item (1) now names the private
  tailnet-only app source shared by all projects, fed by `ipa-send`. Item (2) is unchanged.
- `docs/device-testing.md` needed no change. It only mentions AltStore/SideStore as signers, not this source.

## Checks

- `tailscale serve status` no longer lists 8795. The other serve entries are unchanged.
- curl to the 8795 tailnet URL and to 127.0.0.1:8794 fails to connect.
- The URL from `ipa-send --url` answers HTTP 200.
- The old unit is inactive. `ipa-source` and comeover's units stay active.
- `ipa-send --list` showed only another project's build.
- No build was sent.

## Kept

- The old built files in the runner home's `altstore` folder. The task did not ask to delete them, and they are inert.

## Not verified

- None.
