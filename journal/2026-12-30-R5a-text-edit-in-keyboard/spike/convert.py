"""Text Edit 0.8B to Core ML, one part at a time: convert.py GGUF OUT PART (0-3, head or embedding)."""
import gc
import sys

import coremltools as ct
import coremltools.optimize.coreml as cto
import numpy as np
import torch

import te

gguf, out, which = sys.argv[1], sys.argv[2], sys.argv[3]
w = te.Weights(gguf)

if which == "embedding":
    table = w("token_embd.weight").numpy()
    scale = np.abs(table).max(axis=1) / 127.0
    scale[scale == 0] = 1
    q = np.clip(np.round(table / scale[:, None]), -127, 127).astype(np.int8)
    with open(f"{out}/te-embedding.bin", "wb") as f:
        f.write(q.tobytes())
        f.write(scale.astype(np.float32).tobytes())
    sys.exit()

x = torch.zeros(1, te.DIM, 1, 1)
if which == "head":
    module = te.Head(w).eval()
    example = (x,)
    inputs = [ct.TensorType(name="x", shape=x.shape, dtype=np.float16)]
    outputs = [ct.TensorType(name="tops", dtype=np.float16), ct.TensorType(name="ids", dtype=np.int32)]
    states = None
else:
    a, b = te.PARTS[int(which)]
    module = te.Part(w, a, b).eval()
    mask, cos, sin = te.step_inputs(0)
    example = (x, mask, cos, sin)
    inputs = [ct.TensorType(name=n, shape=t.shape, dtype=np.float16) for n, t in zip(["x", "mask", "cos", "sin"], example)]
    outputs = [ct.TensorType(name="out", dtype=np.float16)]
    states = [ct.StateType(wrapped_type=ct.TensorType(shape=getattr(module, n).shape, dtype=np.float16), name=n)
              for n in module.state_names()]
    if len(sys.argv) > 4:  # stateless: the states go in and come out
        for n in module.state_names():
            t = getattr(module, n).clone()
            example += (t,)
            inputs.append(ct.TensorType(name=n, shape=t.shape, dtype=np.float16))
            outputs.append(ct.TensorType(name=f"new_{n}", dtype=np.float16))
        module = te.Stateless(module).eval()
        states = None

with torch.no_grad():
    traced = torch.jit.trace(module, example, check_trace=False)
del module
gc.collect()
kwargs = dict(inputs=inputs, outputs=outputs, convert_to="mlprogram", compute_precision=ct.precision.FLOAT16,
              minimum_deployment_target=ct.target.iOS18, skip_model_load=True)
if states:
    kwargs["states"] = states
model = ct.convert(traced, **kwargs)
del traced
gc.collect()
config = cto.OptimizationConfig(global_config=cto.OpLinearQuantizerConfig(mode="linear_symmetric", weight_threshold=4096))
model = cto.linear_quantize_weights(model, config)
name = "te-head" if which == "head" else f"te-part{which}"
if len(sys.argv) > 4:
    name = f"tex-part{which}"
model.save(f"{out}/{name}.mlpackage")
print("saved", name)
