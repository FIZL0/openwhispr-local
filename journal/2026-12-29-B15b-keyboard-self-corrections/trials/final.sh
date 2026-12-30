#!/bin/bash
# final.sh TAG [nobuild]
S=/home/ryha/.cache/claude-tmp/claude-1000/s/996457224670/scratchpad
cd /home/ryha/runs/openwhispr-local/s1; export OWL_DEVICE_WAIT=3000
python3 -I $S/mknew.py $S/holdout.tsv > $S/cleanup-set.tsv
export SWIFT_TOOLCHAIN=~/.local/share/swift/swift-6.4.2-RELEASE-ubuntu24.04 IOS_SDK=~/.local/share/ios-sdk/iPhoneOS27.1.sdk
timeout 1500 ios/build.sh --device > $S/build.log 2>&1 || { grep -A4 "error:" $S/build.log | head -30; exit 1; }
for t in a b c; do tools/cleanup-score.sh --keep --no-build --runs 2 --out $S/$1$t > $S/$1$t.log 2>&1 && break; echo "try $t:"; grep -v '^ ' $S/$1$t.log | tail -4; done
head -5 $S/$1$t/scores.md; grep "\*\*no" $S/$1$t/scores.md
for n in keyboard app; do awk -F'\t' -v n=$n '!/^#/{s+=$2;c++;if($2>m)m=$2;if($2>2)o++}END{print n,s/c,m,o+0" over 2s of",c}' $S/$1$t/cleanup-$n.txt; done
$S/go.sh $1h
