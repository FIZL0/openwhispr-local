# Setup outside the repo

Changes made outside this repository that the project relies on.

## Shared app source (ipa-source)

Builds go to the private, tailnet-only app source that all projects share, with `ipa-send` (the command from the
ipa-source repo, see its README). The runner does it after every merge that changes the app (`[hooks] merge`). Its first send writes the user unit `ipa-source` (127.0.0.1:8796)
and a `tailscale serve` entry on https 8797. `tailscale serve --https=8797 off` removes that entry. This belongs to
ipa-source, not to this project, so do not undo it here.

```
tools/publish.sh
```

It keeps the last published commit in `owl-published` in the git directory; delete that file to publish again with
nothing changed.

Why: the phone installs the app from that source (iFizBox, AltStore or SideStore signs it). Without a send, the app
still builds but cannot be installed from it.

### Retired (C1)

A machine that still has the old project-only AltStore source: run
`systemctl --user disable --now openwhispr-local-altstore.service`, delete the unit file
`openwhispr-local-altstore.service` from the user systemd directory, run `systemctl --user daemon-reload`, and run
`tailscale serve --https=8795 off`. The old built files under `<runner home>/altstore` can be deleted.
