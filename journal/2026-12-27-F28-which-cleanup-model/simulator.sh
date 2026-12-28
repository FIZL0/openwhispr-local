# For tools/device-test.sh sim --then: a picture of Settings > Models.
sim() { SIMBOX_HOME=$HOME/.local/share/simbox/home "$HOME/.local/share/simbox/venv/bin/simbox" -q native "$@"; }
sim snapshot ifizbox >"$out/snapshot.txt" 2>&1
sim tap ifizbox "button:Settings"
sleep 3
shot settings
ui tap 603 687
sleep 3
shot models
