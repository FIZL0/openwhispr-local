# F31: every merge that changes the app publishes its build

The person asked for the latest builds on the shared app source. Until now only the finished app was to go there.

- `tools/publish.sh` builds the unsigned IPA and sends it with `ipa-send`. `[hooks] merge` runs it after each landing.
- It compares what the app is built from (`ios/` without tests and docs, `NOTICE`, `docs/licenses`) with the last
  published commit, kept in `owl-published` in the git directory. A failure leaves that file alone, so the next merge
  tries again.
- `merge` and not `idle`: the run is seldom idle, and the person wants the latest.

## Checks

- First run: published 0.1.252 (252), and `ipa-send --list` shows it.
- Second run: "the app has not changed since 0e5eece; nothing to do", exit 0.

## Not verified

- The hook firing by itself: it can only do so once this is merged.
- Installing this build from the source with AltStore.
