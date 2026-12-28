"""pick.py: take 10 FLEURS dev clips per language (distinct sentences, 4-20 s) into spike/ios/clips, with refs.tsv."""
import io, tarfile, wave
from pathlib import Path

here = Path("/home/ryha/.cache/claude-tmp/claude-1000/s/328454396618/scratchpad")
out = here / "spike/ios/clips"
out.mkdir(parents=True, exist_ok=True)
refs = []
for lang in ("en", "de"):
    text = {}
    for line in (here / f"clips-dl/{lang}_dev.tsv").read_text().splitlines():
        cols = line.split("\t")
        text[cols[1]] = (cols[0], cols[2])
    seen, n = set(), 0
    with tarfile.open(here / f"clips-dl/{lang}_dev.tar.gz", "r:gz") as tar:
        for member in tar:
            name = member.name.split("/")[-1]
            if n == 10 or name not in text or text[name][0] in seen or not member.isfile():
                continue
            data = tar.extractfile(member).read()
            secs = len(data) / (16000 * 4)  # FLEURS wavs are 16 kHz mono float32
            if not 4 <= secs <= 20:
                continue
            seen.add(text[name][0])
            n += 1
            file = f"{lang}{n:02d}.wav"
            (out / file).write_bytes(data)
            refs.append(f"{file}\t{secs:.1f}\t{text[name][1]}")
(here / "refs.tsv").write_text("\n".join(refs) + "\n")
print(len(refs))
