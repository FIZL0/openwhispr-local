# For tools/device-test.sh --then: F16's iphone.sh as it is, but what only looks is asked once more when WebDriverAgent
# drops a connection, which ended both earlier runs.
wda() {
  python3 -I "$root/tools/wda.py" "$@" && return
  case $1 in wait|text|seen) sleep 3; python3 -I "$root/tools/wda.py" "$@" ;; *) return 1 ;; esac
}
. "$root/journal/2026-12-28-F16-model-residency/iphone.sh"
