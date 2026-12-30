"""run_torch.py with every large weight rounded to int8 per output channel, as the Core ML conversion does."""
import sys

import torch

import te

load = te.Weights.__call__


def rounded(self, name):
    w = load(self, name)
    if w.numel() > 4096 and w.dim() == 2:
        scale = w.abs().amax(dim=1, keepdim=True) / 127
        scale[scale == 0] = 1
        w = torch.round(w / scale) * scale
    return w


te.Weights.__call__ = rounded
exec(open(sys.argv[0].replace("run_fake.py", "run_torch.py")).read())
