#!/bin/bash
# press.sh ID X Y FILE: a screenshot while X Y is held. ID holds the lock (iFizBox's tools/ui-7.sh lock ID).
set -eu
lock=${XDG_RUNTIME_DIR:-/tmp}/ifizbox-7-ui.lock/owner
[ "$(cat "$lock" 2>/dev/null)" = "$1" ] || { echo "take the iPhone 7's lock first" >&2; exit 1; }
shift
touch "$lock"
ssh 7 "P=/var/jb/usr/local/bin/phonectl; \$P swipe $1 $2 $1 $2 2.5 >/dev/null 2>&1 & sleep 1; /var/jb/usr/local/bin/phonectl shot -; wait" > "$3"
