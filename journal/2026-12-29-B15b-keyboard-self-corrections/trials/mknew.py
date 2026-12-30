import csv,sys
for r in csv.DictReader(open(sys.argv[1],newline=""),delimiter="\t",quoting=csv.QUOTE_NONE): print(f"new@{r['name']}\t{r['raw']}")
