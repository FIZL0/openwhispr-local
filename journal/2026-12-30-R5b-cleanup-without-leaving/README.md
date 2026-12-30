# R5b: Text Edit without opening the app

Findings: `docs/research/cleanup-without-leaving.md`.

First session (2026-12-29) built a throwaway copy of the app and ran E1 to E6 on the Test iPhone; it ended before
writing anything. The second session (2026-12-30) wrote the findings from its logs and ran E7.

- `scripts/`: what ran, as `tools/device-test.sh --keep --no-build --then SCRIPT` from the throwaway copy (`main.sh`
  ran the unchanged app). `$root` was that copy.
- `logs/`: the throwaway build's own log (`spike.log`) and the app log of the runs the findings use.
- The throwaway code is not kept: it is not for shipping.

## E7: what failed on the way

1. The first run stopped at the microphone question: `allow_mic` added to `e7.sh`.
2. The second lost the connection to the iPhone's test driver (`RemoteDisconnected`).
3. The third found the speech model gone (another run had removed the app's data): `setup.sh` first (`all3.sh`).
4. The fourth ran all six: the app never started, the raw text went in after 10 s each time.

## Cleaning the iPhone

`tools/device-test.sh` without `--keep`, on the throwaway copy and then on the unchanged app, left the app and its
keyboard uninstalled and no `OpenWhisprLocal` folder in the App Group. The spike's partial download in the group's
`Library/Caches` needed one added line in the throwaway `TestInput.resetIfAsked`. The group's settings file holds no
spike keys. `owl-aside/Models/fake.bin` is still in the group: it is not the spike's (it is
from T4's device test rig, see its journal).

Filed: F47 (build the recommendation).

## Not verified

See the end of the findings page.
