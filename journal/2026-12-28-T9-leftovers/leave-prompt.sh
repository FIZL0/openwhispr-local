# A --then file for tools/device-test.sh: ends the run with iOS's question about the microphone still on the screen.
#   IFIZBOX_UI_TIDY=0 tools/device-test.sh --keep --then journal/2026-12-28-T9-leftovers/leave-prompt.sh
# The next run without --keep must pass and clean up.
open_app
wda tap "label == 'Debug'"
wda tap "label == 'Start session'"
wda wait "type == 'XCUIElementTypeButton' AND name == 'Allow'" 10
shot prompt-left
