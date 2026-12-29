#!/usr/bin/env bash
# Pixels that differ between two folders of pictures, the status bar (its clock) left out:  compare.sh BEFORE AFTER
for f in "$1"/*.png; do
  name=${f##*/}
  # The fifth of a second a spinner is in also differs; look at the picture of one that is not 0.
  n=$(magick compare -metric AE "${f}[1206x2440+0+180]" "$2/${name}[1206x2440+0+180]" null: 2>&1)
  echo "$name $n"
done
