import sys
S=sys.argv[1]
raw=" ".join(open("journal/2026-12-29-F40-keyboard-cleanup/said.txt").read().split())
raw=" ".join(raw.split()[:460])
open(S+"/cleanup-set.tsv","a").write(f"new@h-take\t{raw}\n")
open(S+"/holdout.tsv","a").write(f"h-take\tkept long\t{raw}\t{raw}\t\t\n")
print(raw[:1500])
