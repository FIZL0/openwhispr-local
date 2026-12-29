# A --then file for tools/device-test.sh: Settings in Hex's look on the test iPhone. It changes settings, sees that they
# are kept, and downloads a small model (Speaker labels) and a part of Ribbon 1, pausing, resuming and deleting it.
#   tools/device-test.sh --then THIS
back() { wda tap "name == 'BackButton'"; sleep 1; }
settings() { wda launch "$app"; sleep 2; wda tap "name == 'openSettings'"; sleep 1; }
wda launch "$app"; sleep 3; wda tap "name == 'setupLater'" 5; sleep 1
settings; shot settings

say "one setting changed, and kept after a restart"
wda on "type == 'XCUIElementTypeSwitch' AND name == 'cleansWhileTalking'"
wda tap "type == 'XCUIElementTypeButton' AND label == 'Raw'"; sleep 1; shot changed
settings
wda wait "type == 'XCUIElementTypeSwitch' AND name == 'cleansWhileTalking' AND value == '1'" 5
wda wait "label == 'Inserts the words as they were heard.'" 5; shot kept

say "the keyboard page knows the keyboard works"
wda tap "label BEGINSWITH 'Keyboard'"; sleep 2; wda wait "label BEGINSWITH 'It works'" 5; shot keyboard; back

say "a model's progress"
wda tap "label BEGINSWITH 'Models'"; sleep 1; shot models
wda tap "label == 'Download Ribbon 1'"
wda wait "name == 'status ribbon-1' AND label CONTAINS ' of '" 60; sleep 6; shot downloading
say "status: $(wda text "name == 'status ribbon-1'")"
sleep 4; say "status: $(wda text "name == 'status ribbon-1'")"
wda tap "label == 'Pause Ribbon 1'"; wda wait "name == 'status ribbon-1' AND label BEGINSWITH 'Paused'" 10; sleep 1; shot paused
wda tap "label == 'Delete Ribbon 1'"; sleep 1; shot delete
wda tap "type == 'XCUIElementTypeButton' AND label == 'Delete'"; wda wait "label == 'Download Ribbon 1'" 10
wda tap "label == 'Download Speaker labels'"
wda wait "name == 'status speaker-labels' AND label CONTAINS 'downloaded'" 300; shot downloaded
back

say "a menu, the language and the prompt"
wda tap "type == 'XCUIElementTypeButton' AND name == 'idleTimeout'"; sleep 1; shot menu
wda tap "label == '10 minutes'"; sleep 1; wda wait "name == 'idleTimeout' AND value == '10 minutes'" 5; shot picked
wda tap "label BEGINSWITH 'Language'"; sleep 1
wda tap "type == 'XCUIElementTypeSearchField'"; sleep 1; ui type Germ; sleep 1
wda tap "type == 'XCUIElementTypeButton' AND label == 'German'"; sleep 1; shot language
settings; wda wait "label == 'Language, German'" 5
ui swipe 590 2000 590 700 0.3; sleep 1; shot lower
wda tap "label BEGINSWITH 'Cleanup prompt'"; sleep 1
wda tap "name == 'promptEditor'"; sleep 1; ui type "MINE "; sleep 1; shot prompt-typing
wda tap "type == 'XCUIElementTypeButton' AND label == 'Done'"; sleep 1
wda tap "label == 'Reset to default'"; sleep 1; shot prompt-reset
ui tap 537 1606; sleep 1; shot prompt-after  # by place: the row behind the question has the same name
back; wda wait "label == 'Cleanup prompt, Default'" 5
