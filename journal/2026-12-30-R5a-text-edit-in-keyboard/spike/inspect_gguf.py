import sys
from gguf import GGUFReader

r = GGUFReader(sys.argv[1])
for name, field in r.fields.items():
    if name.startswith("tokenizer.ggml.tokens") or name.startswith("tokenizer.ggml.merges") or name.startswith("tokenizer.ggml.token_type"):
        continue
    if name.startswith("tokenizer.chat_template"):
        continue
    try:
        print(name, field.contents())
    except Exception as e:
        print(name, "?", e)
seen = set()
for t in r.tensors:
    n = t.name
    if n.startswith("blk.") and not (n.startswith("blk.0.") or n.startswith("blk.3.")):
        continue
    print(n, list(t.shape), t.tensor_type.name)
