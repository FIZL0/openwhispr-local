#!/bin/sh
# Take the iPhone 15's lock for this task, waiting up to $1 seconds.
end=$(($(date +%s) + $1))
until sh /home/ryha/repos/iFizBox/tools/ui-15.sh lock owl-R4 2>/dev/null; do
  [ "$(date +%s)" -lt "$end" ] || { echo "still busy"; exit 75; }
  sleep 20
done
echo "locked"
