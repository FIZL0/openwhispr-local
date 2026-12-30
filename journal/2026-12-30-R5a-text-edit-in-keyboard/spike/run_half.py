"""run_torch.py with weights, inputs and states in 16-bit floats."""
import sys

import torch

import te

for cls in (te.Part, te.Head):
    old = cls.__init__

    def made(self, *args, _old=old):
        _old(self, *args)
        self.half()

    cls.__init__ = made

forward = te.Part.forward
te.Part.forward = lambda self, x, mask, cos, sin: forward(self, x.half(), mask.half(), cos.half(), sin.half())
head_forward = te.Head.forward
te.Head.forward = lambda self, x: head_forward(self, x.half())
exec(open(sys.argv[0].replace("run_half.py", "run_torch.py")).read())
