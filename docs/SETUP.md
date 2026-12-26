# Setup outside the repo

Changes made outside this repository that the project relies on.

## AltStore source (T2)

`tools/altstore.sh` sets up these on its first run:

- `~/.config/systemd/user/openwhispr-local-altstore.service`: `python3 -m http.server <local port> --bind 127.0.0.1
  --directory <runner home>/altstore`, with stderr dropped (no access log). The local port defaults to 8794. It is
  enabled and started. The script rewrites the unit when the port or the folder changes.
- A `tailscale serve --bg --https=8795` entry that proxies to that port (tailnet only, never funnel). `tailscale serve
  --https=8795 off` removes it.

Why: AltStore on the Test iPhone reads the source from there. Without these, the script still builds, but nothing
serves the source. comeover uses 8792 and 8793, so these ports differ.

The toolchain paths default in the script, so no env file is needed.

To undo the unit: `systemctl --user disable --now openwhispr-local-altstore.service`, then delete the unit file.
