# For tools/device-test.sh sim --then: pictures of Recent with nothing in it, then with one entry, in light and after
# Copy and Delete. The entry is written straight into the simulator's files, which lie on this desktop.
containers=$HOME/.local/share/x86sim/var/device-a64-ifizbox/data/Containers
seed() {
  python3 -I - "$containers" "$app" <<'PY'
import json, pathlib, plistlib, sys, time, uuid
containers, app = pathlib.Path(sys.argv[1]), sys.argv[2]
def owner(folder):
    try: return plistlib.loads((folder / ".com.apple.mobile_container_manager.metadata.plist").read_bytes())["MCMMetadataIdentifier"]
    except (OSError, KeyError): return ""
groups = {owner(f): f for f in (containers / "Shared/AppGroup").iterdir()}
data = [f for f in (containers / "Data/Application").iterdir() if owner(f) == app]
print("groups:", sorted(g for g in groups if "ryha" in g), "app:", data)
# Every place PendingResultStore.shared can be: ours is the one the app reads.
places = [f / "OpenWhisprLocal" for g, f in groups.items() if g.startswith("group.com.ryha.")]
places += [f / "Library/Application Support" for f in data]
name = str(uuid.uuid4()).upper()
entry = {"dictation": name, "text": "Can we move the review to Thursday? I still need the numbers from Priya.",
         "raw": "um can we move the review to thursday i still need the the numbers from priya", "notes": [],
         "isCleaning": False, "savedAt": time.time() - 978307200 - 600}
for place in places:
    folder = place / "PendingResults"
    folder.mkdir(parents=True, exist_ok=True)
    (folder / (name + ".json")).write_text(json.dumps(entry))
    print("wrote", folder)
PY
}
sim() { SIMBOX_HOME=$HOME/.local/share/simbox/home "$HOME/.local/share/simbox/venv/bin/simbox" -q native "$@"; }
sim snapshot ifizbox >"$out/first.txt" || true
sim tap ifizbox "button:Recent"
sleep 2
shot recent-empty
seed
sleep 4
shot recent-one
sim snapshot ifizbox >"$out/one.txt" || true
sim tap ifizbox "button:Copy"
sleep 1
shot recent-copied
sim tap ifizbox "button:Delete"
sleep 2
shot recent-ask
sim snapshot ifizbox >"$out/ask.txt" || true
