# A --then file for tools/device-test.sh (check.sh here): the model is there without a download.
open_app; wda tap "name == 'openSettings'"; wda tap "label BEGINSWITH 'Models'"
wda wait "name BEGINSWITH 'status ribbon' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" 30
shot model-stayed
