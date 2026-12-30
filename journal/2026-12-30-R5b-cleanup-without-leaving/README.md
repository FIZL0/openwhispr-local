# R5b: Text Edit without opening the app

Findings: `docs/research/cleanup-without-leaving.md`.

First session (2026-12-29) built a throwaway copy of the app and ran E1 to E6 on the Test iPhone; it ended before
writing anything. The second session (2026-12-30) wrote the findings from its logs and ran E7.

- `scripts/`: what ran, as `tools/device-test.sh --keep --no-build --then SCRIPT` from the throwaway copy (`main.sh`
  ran the unchanged app). `$root` was that copy.
- `logs/`: the throwaway build's own log (`spike.log`) and the app log of the runs the findings use.
- The throwaway code is not kept: it is not for shipping.
