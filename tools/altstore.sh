#!/usr/bin/env bash
# Build the unsigned IPA and publish it to a local AltStore source on the tailnet only.
# (From comeover's tools/altstore.sh.)
#
#   tools/altstore.sh          build, add the IPA to the source, serve it
#   tools/altstore.sh --url    print the source URL
#
# Meant for agent-runner's idle hook ([hooks] idle = "tools/altstore.sh"), fine to run by hand. It tells nobody:
# no Taildrop and no "notify:" line, as the person wants to hear only about the finished app (AGENTS.md).
# The source lives in $AGENT_RUNNER_HOME/altstore (default ~/runs/openwhispr-local/altstore), never in the repo.
# It is served by a stdlib static server on 127.0.0.1:$ALTSTORE_LOCAL_PORT (systemd user unit
# openwhispr-local-altstore) behind `tailscale serve` on https port $ALTSTORE_PORT: tailnet only, never funnel.
# 8794/8795 are this project's; 8792/8793 are comeover's.
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
out=${AGENT_RUNNER_HOME:-$HOME/runs/openwhispr-local}/altstore
port=${ALTSTORE_PORT:-8795}
local_port=${ALTSTORE_LOCAL_PORT:-8794}
host=$(tailscale status --json | python3 -c 'import json,sys; print(json.load(sys.stdin)["Self"]["DNSName"].rstrip("."))')
base=https://$host:$port
case ${1:-} in
  --url) echo "$base/apps.json"; exit 0 ;;
  "") ;;
  *) echo "usage: altstore.sh [--url]" >&2; exit 2 ;;
esac

# The hook does not load the shell's rc file: AGENTS.md's defaults.
export SWIFT_TOOLCHAIN=${SWIFT_TOOLCHAIN:-$HOME/.local/share/swift/swift-6.4.2-RELEASE-ubuntu24.04}
export IOS_SDK=${IOS_SDK:-$HOME/.local/share/ios-sdk/iPhoneOS27.1.sdk}
mkdir -p "$out"

last() {  # last KEY: that field of the newest published version, or nothing
  python3 -c 'import json,sys
try: print(json.load(open(sys.argv[1]))["apps"][0]["versions"][0][sys.argv[2]])
except (OSError, ValueError, LookupError): pass' "$out/apps.json" "$1"
}

serve() {  # the static server (a user unit) and tailscale serve; both idempotent
  local unit=$HOME/.config/systemd/user/openwhispr-local-altstore.service want
  want="[Unit]
Description=OpenWhispr Local AltStore source (static files, 127.0.0.1 only)
[Service]
ExecStart=/usr/bin/python3 -m http.server $local_port --bind 127.0.0.1 --directory $out
StandardError=null
Restart=on-failure
[Install]
WantedBy=default.target"
  if [ "$(cat "$unit" 2>/dev/null)" != "$want" ]; then
    mkdir -p "$(dirname "$unit")"
    printf '%s\n' "$want" > "$unit"
    systemctl --user daemon-reload
    systemctl --user restart openwhispr-local-altstore.service
  fi
  systemctl --user enable --now --quiet openwhispr-local-altstore.service
  tailscale serve --bg --https="$port" "http://127.0.0.1:$local_port" >/dev/null
}

# The build number is the commit count: nothing to build when this commit was published already.
build=$(git -C "$repo" rev-list --count HEAD)
published=$(last buildVersion)
if [ "$build" -le "${published:-0}" ]; then
  serve
  echo "altstore: build $build is not above the last published ($published); nothing to do"
  exit 0
fi

"$repo/ios/build.sh" --unsigned
cp "$repo/ios/icon/AppIcon1024.png" "$out/icon.png"

notes=${AGENT_RUNNER_LANDED:-}
if [ -z "$notes" ]; then
  range=HEAD
  since=$(last commit)
  if [ -n "$since" ] && git -C "$repo" merge-base --is-ancestor "$since" HEAD 2>/dev/null; then range=$since..HEAD; fi
  notes=$(git -C "$repo" log --no-merges --invert-grep --grep='^plan:' --format=%s -n 20 "$range")
fi

python3 -I - "$repo/ios/build/OpenWhisprLocal-unsigned.ipa" "$out" "$base" "$(git -C "$repo" rev-parse HEAD)" "$notes" \
  "$repo"/ios/Bundle/*.entitlements <<'PY'
import json, os, plistlib, re, shutil, sys, zipfile
from datetime import datetime, timezone
ipa, out, base, commit, notes, *ents = sys.argv[1:]
with zipfile.ZipFile(ipa) as z:
    plists = {n: plistlib.loads(z.read(n)) for n in z.namelist()
              if re.fullmatch(r"Payload/[^/]+\.app/(PlugIns/[^/]+\.appex/)?Info\.plist", n)}
info = next(p for n, p in plists.items() if "/PlugIns/" not in n)
ver, build = info["CFBundleShortVersionString"], info["CFBundleVersion"]
src_path = os.path.join(out, "apps.json")
try:
    versions = json.load(open(src_path))["apps"][0]["versions"]
except (OSError, ValueError, LookupError):
    versions = []
fname = f"OpenWhisprLocal-{build}.ipa"
shutil.copy(ipa, os.path.join(out, fname))
versions.insert(0, {"version": ver, "buildVersion": build, "commit": commit,
                    "date": datetime.now(timezone.utc).isoformat(timespec="seconds"),
                    "localizedDescription": notes.strip() or "New build.",
                    "downloadURL": f"{base}/{fname}", "size": os.path.getsize(ipa),
                    "minOSVersion": info["MinimumOSVersion"]})
old, versions = versions[5:], versions[:5]  # keep the last 5 builds
# AltStore compares these with the app before it installs: read them from what was built, never by hand.
entitlements = sorted({key for path in ents for key in plistlib.load(open(path, "rb"))})
privacy = {k: v for p in plists.values() for k, v in p.items() if k.endswith("UsageDescription")}
about = ("Dictation keyboard with speech recognition and cleanup on the phone. No account. "
         "Unofficial: not affiliated with OpenWhispr / Gizmo Labs.")
src = {"name": "OpenWhispr Local", "identifier": info["CFBundleIdentifier"] + ".source",
       "sourceURL": base + "/apps.json", "iconURL": base + "/icon.png",
       "apps": [{"name": "OpenWhispr Local", "bundleIdentifier": info["CFBundleIdentifier"], "developerName": "FIZL0",
                 "localizedDescription": about, "iconURL": base + "/icon.png", "category": "utilities",
                 "appPermissions": {"entitlements": entitlements, "privacy": privacy}, "versions": versions}],
       "news": []}
with open(src_path + ".tmp", "w") as f:
    json.dump(src, f, indent=2)
os.replace(src_path + ".tmp", src_path)
for v in old:
    try: os.remove(os.path.join(out, v["downloadURL"].rsplit("/", 1)[1]))
    except OSError: pass
print(f"published: OpenWhispr Local {ver} ({build})")
PY

serve
echo "source: $base/apps.json"
