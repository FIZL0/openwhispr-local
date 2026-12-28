#!/usr/bin/env bash
# Runs phone-checks.sh on the test iPhone: run.sh OUT. It starts server.py on this machine and lets the iPhone reach it
# over https through Tailscale (this machine's firewall blocks plain Wi-Fi), for this run only.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
port=8799
key=t11-$RANDOM$RANDOM
name=$(tailscale status --json | python3 -Ic 'import json, sys; print(json.load(sys.stdin)["Self"]["DNSName"].rstrip("."))')
values=$(mktemp)
python3 -I "$here/server.py" $port "$key" "$values" &
server=$!
trap 'kill $server; tailscale serve --https='$port' off; rm -f "$values"' EXIT
tailscale serve --bg --https=$port http://127.0.0.1:$port
sleep 2
curl -fsS "https://$name:$port/" >/dev/null
export OWL_SERVER=https://$name:$port OWL_SERVER_KEY=$key OWL_SERVER_MODEL=qwen2.5:14b
export OWL_PAGE=https://$name:$port/ OWL_VALUES=$values
code=0
"$root/tools/device-test.sh" --out "$1" --then "$here/phone-checks.sh" || code=$?
cp "$values" "$1/values.jsonl"
exit $code
