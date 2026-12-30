#!/bin/bash
S=/home/ryha/.cache/claude-tmp/claude-1000/s/996457224670/scratchpad
cd /home/ryha/runs/openwhispr-local/s1; export OWL_DEVICE_WAIT=3000
python3 -I $S/mknew.py $S/holdout.tsv > $S/cleanup-set.tsv
export SWIFT_TOOLCHAIN=~/.local/share/swift/swift-6.4.2-RELEASE-ubuntu24.04 IOS_SDK=~/.local/share/ios-sdk/iPhoneOS27.1.sdk
python3 -I $S/long.py $S >/dev/null
timeout 1500 ios/build.sh --device > $S/build.log 2>&1 || { grep -A4 "error:" $S/build.log | head -30; exit 1; }
$S/go.sh g4h
for t in a b c; do tools/cleanup-score.sh --no-build --out $S/g4$t > $S/g4$t.log 2>&1 && break; echo "try $t:"; grep -v '^ ' $S/g4$t.log | tail -4; done
head -4 $S/g4$t/scores.md; tail -2 $S/g4$t.log
awk -F'\t' '!/^#/{s+=$2;c++;if($2>m)m=$2}END{print s/c,m,c}' $S/g4$t/cleanup-keyboard.txt
