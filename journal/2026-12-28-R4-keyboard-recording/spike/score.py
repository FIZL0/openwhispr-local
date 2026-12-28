"""score.py REFS_TSV SPIKE_LOG: word error rate per engine and language of the -spikeCompare run.

Both sides are NFKC-folded, lowercased and stripped of punctuation (apostrophes too); number words are not rewritten.
WER = word substitutions + insertions + deletions, summed over the clips, over the reference words.
"""
import re
import sys
import unicodedata
from pathlib import Path


def words(text):
    text = unicodedata.normalize("NFKC", text).casefold()
    text = re.sub(r"['’]", "", text)
    text = re.sub(r"\b(?:[^\W\d]\.){2,}", lambda m: m[0].replace(".", ""), text)  # U.N. is UN
    text = re.sub(r"(?<=\d)[.,](?=\d{3}\b)", "", text)  # 26,000 and 26.000 are 26000
    text = re.sub(r"(?<!\d)[.,:]|[.,:](?!\d)", " ", text)
    text = re.sub(r"[^\w\s.,:]", " ", text)
    return text.split()



# The same word written another way, as seen in this run: the second table counts these as right.
SAME = {"sechsunddreißig": "36", "hundertsechzehn": "116", "sechs": "6", "zwei": "2", "1000s": "thousands",
        "youre": "you are", "chillies": "chilies"}


def same(tokens):
    return " ".join(SAME.get(t, t) for t in tokens).split()


def distance(a, b):
    row = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        prev, row[0] = row[0], i
        for j, y in enumerate(b, 1):
            prev, row[j] = row[j], min(row[j] + 1, row[j - 1] + 1, prev + (x != y))
    return row[-1]


refs = {}
for line in Path(sys.argv[1]).read_text().splitlines():
    name, secs, text = line.split("\t")
    refs[name] = (float(secs), text)

got = {"ribbon": {}, "apple": {}}
took = {"ribbon": {}, "apple": {}}
for line in Path(sys.argv[2]).read_text().splitlines():
    if m := re.search(r"\] cmp (\S+) ribbon ([\d.]+) s: (.*)$", line):
        got["ribbon"][m[1]], took["ribbon"][m[1]] = m[3], float(m[2])
    elif m := re.search(r"\] speech (\S+) \([\d.]+ s audio\) in ([\d.]+) s: (.*)$", line):
        got["apple"][m[1]], took["apple"][m[1]] = m[3], float(m[2])

for lang in ("en", "de"):
    names = sorted(n for n in refs if n.startswith(lang))
    total = sum(len(words(refs[n][1])) for n in names)
    for engine in got:
        missing = [n for n in names if n not in got[engine]]
        if missing:
            print(f"{lang} {engine}: MISSING {missing}")
            continue
        errors = {n: distance(words(refs[n][1]), words(got[engine][n])) for n in names}
        loose = sum(distance(same(words(refs[n][1])), same(words(got[engine][n]))) for n in names)
        loose_total = sum(len(same(words(refs[n][1]))) for n in names)
        print(f"{lang} {engine}, same word written another way: {loose}/{loose_total} = {100 * loose / loose_total:.1f}%")
        print(f"{lang} {engine}: {sum(errors.values())}/{total} = {100 * sum(errors.values()) / total:.1f}% WER, "
              f"{sum(refs[n][0] for n in names):.0f} s audio in {sum(took[engine][n] for n in names):.1f} s, "
              f"per clip {' '.join(str(errors[n]) for n in names)}")
