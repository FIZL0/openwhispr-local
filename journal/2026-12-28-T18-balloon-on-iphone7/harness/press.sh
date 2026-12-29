#!/bin/bash
# press.sh X Y FILE: a screenshot while X Y is held
touch "${XDG_RUNTIME_DIR:-/tmp}/ifizbox-7-ui.lock/owner"
ssh 7 "P=/var/jb/usr/local/bin/phonectl; \$P swipe $1 $2 $1 $2 2.5 >/dev/null 2>&1 & sleep 1; /var/jb/usr/local/bin/phonectl shot -; wait" > "$3"
