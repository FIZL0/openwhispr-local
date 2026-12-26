# For tools/device-test.sh sim --then: pictures of Recent with one entry, after Copy, with a second entry whose text is
# empty, while Delete asks, and with nothing left. The entries are written straight into the simulator's files, which
# lie on this desktop, in the App Group a --device build uses there. Deleting them in the app cleans up.
groups=$HOME/.local/share/x86sim/var/device-a64-ifizbox/data/Containers/Shared/AppGroup
seed() {  # seed SECONDS_AGO TEXT RAW
  python3 -I - "$groups" "$@" <<'PY'
import json, pathlib, plistlib, sys, time, uuid
groups, ago, text, raw = pathlib.Path(sys.argv[1]), float(sys.argv[2]), sys.argv[3], sys.argv[4]
def owner(folder):
    try: return plistlib.loads((folder / ".com.apple.mobile_container_manager.metadata.plist").read_bytes())["MCMMetadataIdentifier"]
    except (OSError, KeyError): return ""
[group] = [f for f in groups.iterdir() if owner(f) == "group.com.ryha.sideload.5"]
folder = group / "OpenWhisprLocal/PendingResults"
folder.mkdir(parents=True, exist_ok=True)
name = str(uuid.uuid4()).upper()
(folder / (name + ".json")).write_text(json.dumps({
    "dictation": name, "text": text, "raw": raw, "notes": [], "isCleaning": False,
    "savedAt": time.time() - 978307200 - ago}))
print("left:", len(list(folder.iterdir())))
PY
}
sim() { SIMBOX_HOME=$HOME/.local/share/simbox/home "$HOME/.local/share/simbox/venv/bin/simbox" -q native "$@"; }
# Deletes the first entry. The snapshot before a tap is what the tap looks its target up in.
delete_first() {
  sim snapshot ifizbox >/dev/null 2>&1
  sim tap ifizbox "button:Delete"
  sleep 2
  if [ -n "${1:-}" ]; then shot "$1"; fi
  sim snapshot ifizbox >/dev/null 2>&1
  sim tap ifizbox "button:Delete"
  sleep 2
}
seed 600 "Can we move the review to Thursday? I still need the numbers from Priya." \
  "um can we move the review to thursday i still need the the numbers from priya"
sleep 3
shot first-screen
sim tap ifizbox "button:Recent"
sleep 2
shot recent-one
sim tap ifizbox "button:Copy"
sleep 1
seed 5000 "" "um uh"
sleep 3
shot recent-two
delete_first recent-ask
delete_first
shot recent-none
