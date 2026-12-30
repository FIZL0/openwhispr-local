import csv,sys
S=sys.argv[1]; names=sys.argv[2].split(","); files=sys.argv[3:]
for n in names:
  for f in files:
    for r in csv.DictReader(open(f,encoding="utf-8",newline=""),delimiter="\t",quoting=csv.QUOTE_NONE):
      print(f"{n}@{r['name']}\t{n}|{r['raw']}")
