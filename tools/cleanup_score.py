"""Scores the cleaned texts of docs/research/self-corrections.tsv (tools/cleanup-score.sh runs it).

  cleanup_score.py set SET RUNS                     the lines for the phone: name#run, a tab, the raw transcript
  cleanup_score.py score SET NAME=FILE [NAME=FILE]  the scores and every output, as Markdown; exit 1 with lines missing
  cleanup_score.py check SET                        the set is sound: each wanted text passes, and no raw text of a
                                                    correction does

A text passes when it has every "must have" and none of the "must not have" (whole words, split by "|"), whatever its
case, marks and way of writing numbers. One of the kind "kept whole" needs every wanted word. "word for word" counts those that are the wanted text besides.
"""
import csv
import re
import sys

ONES = "zero one two three four five six seven eight nine ten eleven twelve".split()
TENS = {"twenty": 20, "thirty": 30, "forty": 40, "fifty": 50}
ORDINALS = {"first": "1st", "second": "2nd", "third": "3rd", "fourth": "4th"}


def plain(text):
    text = text.lower().replace("\\n", " ")
    text = re.sub(r"['’]", "", text)
    text = re.sub(r"\b([ap])\.\s?m\b\.?", r"\1m", text)
    text = re.sub(r"(\d)\s?([ap]m)\b", r"\1 \2", text)
    text = re.sub(r"(\d),(?=\d{3})", r"\1", text)
    words = []
    for word in re.findall(r"\w+", text):
        if word in ONES:
            word = str(ONES.index(word))
        word = str(TENS.get(word, ORDINALS.get(word, word)))
        if word != "00":
            words.append(word)
    return " " + " ".join(words) + " "


def has(text, part):
    return f" {part} " in plain(text)


def passes(row, text):
    parts = lambda column: [p for p in row[column].split("|") if p]
    if row["kind"] == "kept whole" and not all(has(text, word) for word in plain(row["wanted"]).split()):
        return False
    return all(has(text, p) for p in parts("must have")) and not any(has(text, p) for p in parts("must not have"))


def read_set(path):
    with open(path, encoding="utf-8", newline="") as file:
        return list(csv.DictReader(file, delimiter="\t", quoting=csv.QUOTE_NONE))


def read_results(path):
    found = {}
    with open(path, encoding="utf-8") as file:
        for line in file:
            if not line.startswith("#"):
                name, seconds, notes, text = line.rstrip("\n").split("\t", 3)
                found.setdefault(name.split("#")[0], []).append((float(seconds), notes, text))
    return found


def check(rows):
    bad = []
    for row in rows:
        if not passes(row, row["wanted"]):
            bad.append(f"{row['name']}: the wanted text does not pass")
        if row["kind"] == "corrected" and passes(row, row["raw"]):
            bad.append(f"{row['name']}: the raw text passes")
    return bad


def score(rows, results):
    kinds = list(dict.fromkeys(row["kind"] for row in rows))
    lines = ["| Cleaned up by | " + " | ".join(kinds) + " | All | Word for word | Raw text inserted |",
             "|---" * (len(kinds) + 4) + "|"]
    for name, found in results.items():
        cells, right, total, exact, failed = [], 0, 0, 0, 0
        for kind in kinds:
            texts = [(row, *r) for row in rows if row["kind"] == kind for r in found.get(row["name"], [])]
            good = [t for t in texts if passes(t[0], t[3])]
            cells.append(f"{len(good)} of {len(texts)}")
            right, total = right + len(good), total + len(texts)
            exact += sum(plain(t[3]) == plain(t[0]["wanted"]) for t in good)
            failed += sum(bool(t[2]) for t in texts)
        lines.append(f"| {name} | {' | '.join(cells)} | {right} of {total} | {exact} | {failed} |")
    lines += ["", "| Name | Raw and wanted | " + " | ".join(results) + " |", "|---" * (len(results) + 2) + "|"]
    for row in rows:
        cells = []
        for found in results.values():
            seen = {}
            for _, notes, text in found.get(row["name"], []):
                key = (passes(row, text), notes, text)
                seen[key] = seen.get(key, 0) + 1
            cells.append("<br>".join(
                ("yes: " if good else "**no**: ") + text.replace("|", "\\|") + (f" ({notes})" if notes else "")
                + (f" ×{count}" if len(seen) > 1 else "") for (good, notes, text), count in seen.items()) or "nothing")
        lines.append(f"| {row['name']} | {row['raw']}<br>→ {row['wanted']} | {' | '.join(cells)} |")
    return lines


def main():
    command, rows = sys.argv[1], read_set(sys.argv[2])
    if command == "set":
        for run in range(1, int(sys.argv[3]) + 1):
            for row in rows:
                print(f"{row['name']}#{run}\t{row['raw']}")
    elif command == "check":
        bad = check(rows)
        print("\n".join(bad) or f"the set is sound: {len(rows)} transcripts")
        sys.exit(bool(bad))
    elif command == "score":
        results = {name: read_results(path) for name, path in (a.split("=", 1) for a in sys.argv[3:])}
        print("\n".join(score(rows, results)))
        sys.exit(any(row["name"] not in found for found in results.values() for row in rows))


main()
