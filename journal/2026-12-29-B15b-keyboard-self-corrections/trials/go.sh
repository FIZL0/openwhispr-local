#!/bin/bash
# go.sh NAME: up to 3 tries, for a dropped WebDriverAgent connection
S=/home/ryha/.cache/claude-tmp/claude-1000/s/996457224670/scratchpad
cd /home/ryha/runs/openwhispr-local/s1
for t in a b c; do
  timeout 3400 tools/device-test.sh --keep --no-build --out $S/$1$t --then $S/then.sh > $S/$1$t.log 2>&1 && break
  echo "try $t failed:"; grep -v '^ ' $S/$1$t.log | tail -4
done
python3 -I $S/score.py $S $S/$1$t/cleanup-keyboard.txt $2
