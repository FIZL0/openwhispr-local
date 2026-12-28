"""Compares the speakers in an exported transcript (Markdown or plain text) with two-speakers.txt, word by word.

  python3 check-turns.py EXPORTED_FILE

Prints how many words went to the right person, and the ones that did not. A speaker is the person most of whose words
they have. Exit 1: not two speakers, more than 1 word in 50 with the wrong one, or under 9 in 10 words found.
"""
import collections
import difflib
import pathlib
import re
import sys


def words(text):
    return re.findall(r"[a-z0-9']+", text.lower().replace("’", "'"))


script = [(w, line[0]) for line in pathlib.Path(__file__).with_name("two-speakers.txt").read_text().splitlines()
          for w in words(line.split("|")[1])]
heard = []
text = pathlib.Path(sys.argv[1]).read_text().split("\n## Transcript\n" if sys.argv[1].endswith(".md") else "\nTRANSCRIPT\n")[1]
for block in text.strip().split("\n\n"):
    who, said = block.split("\n", 1)
    who = re.sub(r"\s*\([\d:]+\)\s*$", "", who).strip("* ")
    heard += [(w, who) for w in words(said)]
pairs = []
matcher = difflib.SequenceMatcher(None, [w for w, _ in script], [w for w, _ in heard], autojunk=False)
for a, b, n in matcher.get_matching_blocks():
    pairs += [(script[a + i], heard[b + i], a + i) for i in range(n)]
counts = collections.Counter((h[1], s[1]) for s, h, _ in pairs)
speakers = {who: max("RA", key=lambda p: counts[who, p]) for who in {h[1] for h in heard}}
wrong = [(at, s[0], s[1], h[1]) for s, h, at in pairs if speakers[h[1]] != s[1]]
print(f"{len(script)} words in the script, {len(heard)} heard, {len(pairs)} the same")
print("speakers:", speakers)
print(f"right person: {len(pairs) - len(wrong)} of {len(pairs)}")
for at, word, person, who in wrong:
    print(f"  word {at} '{word}': said by {person}, given to {who}")
sys.exit(len(speakers) != 2 or len(set(speakers.values())) != 2 or len(wrong) * 50 > len(pairs) or len(pairs) < len(script) * 0.9)
