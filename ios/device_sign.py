#!/usr/bin/env python3
"""What build.sh --device needs before zsign: device_sign.py PROFILE BUNDLE_ID ENTITLEMENTS_OUT INFO_PLIST...

Writes the entitlements for the test iPhone: the profile's App ID and team, one of its App Groups, and the app's own
Keychain group. Nothing else the profile allows (such as its raised memory limit) goes in, so a test runs with what a
user's own signature gives. Then it marks each Info.plist as a test build (OWLTestBuild, which TestInput.swift needs).
AppGroup.swift finds the group in the profile, as it does after iFizBox signed the app.
OWL_TEST_GROUP picks the group; the default is the profile's last by name."""
import os
import plistlib
import subprocess
import sys

GROUPS = "com.apple.security.application-groups"
profile_path, bundle_id, ents_out, *infos = sys.argv[1:]
raw = subprocess.run(["openssl", "smime", "-inform", "der", "-verify", "-noverify", "-in", profile_path],
                     check=True, capture_output=True).stdout
allowed = plistlib.loads(raw)["Entitlements"]
groups = sorted(allowed.get(GROUPS) or [])
if not groups:
    sys.exit(f"ios build: {profile_path} has no App Group, so the app and the keyboard could not share data")
group = os.environ.get("OWL_TEST_GROUP") or groups[-1]
if group not in groups:
    sys.exit(f"ios build: {group} is not in the profile ({', '.join(groups)})")
team = allowed["com.apple.developer.team-identifier"]
app_id = allowed["application-identifier"].split(".", 1)[1]
if app_id.endswith("*"):
    app_id = bundle_id
with open(ents_out, "wb") as f:
    plistlib.dump({"application-identifier": f"{team}.{app_id}", "com.apple.developer.team-identifier": team,
                   "get-task-allow": bool(allowed.get("get-task-allow")), GROUPS: [group],
                   "keychain-access-groups": [f"{team}.{bundle_id}"]}, f)
for path in infos:
    with open(path, "rb") as f:
        info = plistlib.load(f)
    info["OWLTestBuild"] = True
    with open(path, "wb") as f:
        plistlib.dump(info, f)
