"""Text Edit 0.8B (Qwen3.5: gated delta net + gated attention) as a one-token step, from the GGUF's weights.

The math follows llama.cpp b13714 src/models/qwen35.cpp. Everything is [1, C, 1, W] so the Neural Engine takes it.
"""
import math

import numpy as np
import torch
import torch.nn as nn
from gguf import GGUFReader
from gguf.quants import dequantize

LAYERS, DIM, VOCAB, EPS = 24, 1024, 248320, 1e-6
LENGTH = 512  # slots of the attention cache
PARTS = [(0, 6), (6, 12), (12, 18), (18, 24)]
HEAD_PARTS = 8


def full(layer):
    return layer % 4 == 3


class Weights:
    def __init__(self, path):
        self.tensors = {t.name: t for t in GGUFReader(path).tensors}

    def __call__(self, name):
        t = self.tensors[name]
        shape = [int(n) for n in t.shape][::-1]
        data = t.data if t.tensor_type.name in ("F32", "F16") else dequantize(t.data, t.tensor_type)
        return torch.from_numpy(np.array(data, dtype=np.float32).reshape(shape))


def conv(weight, groups=1, width=1):
    out, inp = weight.shape
    c = nn.Conv2d(inp, out, 1, bias=False, device="meta")
    c.weight = nn.Parameter(weight.reshape(out, inp, 1, 1), requires_grad=False)
    return c


def rms(x, weight):
    return x * torch.rsqrt(x.pow(2).mean(dim=1, keepdim=True) + EPS) * weight


class Norm(nn.Module):
    def __init__(self, w):
        super().__init__()
        self.register_buffer("w", w.reshape(1, -1, 1, 1))

    def forward(self, x):
        return rms(x, self.w)


class Mlp(nn.Module):
    def __init__(self, w, i):
        super().__init__()
        self.gate = conv(w(f"blk.{i}.ffn_gate.weight"))
        self.up = conv(w(f"blk.{i}.ffn_up.weight"))
        self.down = conv(w(f"blk.{i}.ffn_down.weight"))

    def forward(self, x):
        return self.down(torch.nn.functional.silu(self.gate(x)) * self.up(x))


class DeltaNet(nn.Module):
    def __init__(self, w, i):
        super().__init__()
        p = f"blk.{i}."
        self.qkv = conv(w(p + "attn_qkv.weight"))
        self.z = conv(w(p + "attn_gate.weight"))
        self.beta = conv(w(p + "ssm_beta.weight"))
        self.alpha = conv(w(p + "ssm_alpha.weight"))
        self.out = conv(w(p + "ssm_out.weight"))
        self.register_buffer("kernel", w(p + "ssm_conv1d.weight").reshape(6144, 1, 1, 4))
        self.register_buffer("dt", w(p + "ssm_dt.bias").reshape(1, 16, 1, 1))
        self.register_buffer("a", w(p + "ssm_a").reshape(1, 16, 1, 1))  # already -exp(A_log)
        self.register_buffer("norm", w(p + "ssm_norm.weight").reshape(1, 1, 1, 128))

    def forward(self, x, past, state):
        window = torch.cat([past, self.qkv(x)], dim=3)
        mixed = torch.nn.functional.silu(torch.nn.functional.conv2d(window, self.kernel, groups=6144))
        q = mixed[:, 0:2048].reshape(1, 16, 1, 128)
        k = mixed[:, 2048:4096].reshape(1, 16, 1, 128)
        v = mixed[:, 4096:6144].reshape(1, 16, 1, 128)
        q = q * torch.rsqrt(q.pow(2).sum(dim=3, keepdim=True) + EPS) / math.sqrt(128)
        k = k * torch.rsqrt(k.pow(2).sum(dim=3, keepdim=True) + EPS)
        beta = torch.sigmoid(self.beta(x))
        decay = torch.exp(torch.nn.functional.softplus(self.alpha(x) + self.dt) * self.a)
        state = state * decay
        delta = (v - torch.matmul(k, state)) * beta
        state = state + torch.matmul(k.transpose(2, 3), delta)
        o = torch.matmul(q, state)
        o = o * torch.rsqrt(o.pow(2).mean(dim=3, keepdim=True) + EPS) * self.norm
        z = self.z(x).reshape(1, 16, 1, 128)
        o = o * torch.nn.functional.silu(z)
        return self.out(o.reshape(1, 2048, 1, 1)), window[:, :, :, 1:], state


class Attention(nn.Module):
    def __init__(self, w, i):
        super().__init__()
        p = f"blk.{i}."
        self.q = conv(w(p + "attn_q.weight"))
        self.k = conv(w(p + "attn_k.weight"))
        self.v = conv(w(p + "attn_v.weight"))
        self.out = conv(w(p + "attn_output.weight"))
        self.register_buffer("qn", w(p + "attn_q_norm.weight").reshape(1, 1, 1, 256))
        self.register_buffer("kn", w(p + "attn_k_norm.weight").reshape(1, 1, 1, 256))

    def forward(self, x, keys, values, mask, cos, sin):
        def norm(t, w):
            return t * torch.rsqrt(t.pow(2).mean(dim=3, keepdim=True) + EPS) * w

        def rope(t):
            a, b, rest = t[..., 0:32], t[..., 32:64], t[..., 64:]
            turned = torch.cat([-b, a], dim=3)
            return torch.cat([torch.cat([a, b], dim=3) * cos + turned * sin, rest], dim=3)

        full_q = self.q(x).reshape(1, 8, 1, 512)
        q, gate = full_q[..., 0:256], full_q[..., 256:512]
        q = rope(norm(q, self.qn))
        k = rope(norm(self.k(x).reshape(1, 2, 1, 256), self.kn))
        v = self.v(x).reshape(1, 2, 1, 256)
        # keys, values: [1, 2 heads, LENGTH, 256], newest last.
        keys = torch.cat([keys[:, :, 1:, :], k], dim=2)
        values = torch.cat([values[:, :, 1:, :], v], dim=2)
        k0, k1 = keys[:, 0:1], keys[:, 1:2]
        v0, v1 = values[:, 0:1], values[:, 1:2]
        kk = torch.cat([k0, k0, k0, k0, k1, k1, k1, k1], dim=1)
        vv = torch.cat([v0, v0, v0, v0, v1, v1, v1, v1], dim=1)
        scores = torch.matmul(q, kk.transpose(2, 3)) / 16.0 + mask
        o = torch.matmul(torch.softmax(scores, dim=3), vv)
        o = o * torch.sigmoid(gate)
        return self.out(o.reshape(1, 2048, 1, 1)), keys, values


class Part(nn.Module):
    """Layers [a, b). Its states are buffers: Core ML keeps them in place (MLState)."""

    def __init__(self, w, a, b):
        super().__init__()
        self.a, self.b = a, b
        self.before = nn.ModuleList(Norm(w(f"blk.{i}.attn_norm.weight")) for i in range(a, b))
        self.mix = nn.ModuleList((Attention if full(i) else DeltaNet)(w, i) for i in range(a, b))
        self.between = nn.ModuleList(Norm(w(f"blk.{i}.post_attention_norm.weight")) for i in range(a, b))
        self.mlp = nn.ModuleList(Mlp(w, i) for i in range(a, b))
        for i in range(a, b):
            if full(i):
                self.register_buffer(f"keys{i}", torch.zeros(1, 2, LENGTH, 256))
                self.register_buffer(f"values{i}", torch.zeros(1, 2, LENGTH, 256))
            else:
                self.register_buffer(f"past{i}", torch.zeros(1, 6144, 1, 3))
                self.register_buffer(f"state{i}", torch.zeros(1, 16, 128, 128))

    def state_names(self):
        names = []
        for i in range(self.a, self.b):
            names += [f"keys{i}", f"values{i}"] if full(i) else [f"past{i}", f"state{i}"]
        return names

    def step(self, x, mask, cos, sin, states):
        states, new = list(states), []
        for n, i in enumerate(range(self.a, self.b)):
            y = self.before[n](x)
            first, second = states.pop(0), states.pop(0)
            if full(i):
                y, first, second = self.mix[n](y, first, second, mask, cos, sin)
            else:
                y, first, second = self.mix[n](y, first, second)
            new += [first, second]
            x = x + y
            x = x + self.mlp[n](self.between[n](x))
        return x, new

    def forward(self, x, mask, cos, sin):
        states = [getattr(self, n) for n in self.state_names()]
        x, new = self.step(x, mask, cos, sin, states)
        for old, value in zip(states, new):
            old[:] = value
        return x


class Stateless(nn.Module):
    def __init__(self, part):
        super().__init__()
        self.part = part

    def forward(self, x, mask, cos, sin, *states):
        x, new = self.part.step(x, mask, cos, sin, states)
        return (x, *new)


class Head(nn.Module):
    def __init__(self, w):
        super().__init__()
        self.norm = Norm(w("output_norm.weight"))
        table = w("token_embd.weight")
        self.size = VOCAB // HEAD_PARTS
        self.convs = nn.ModuleList(conv(table[n * self.size:(n + 1) * self.size].clone()) for n in range(HEAD_PARTS))

    def forward(self, x):
        x = self.norm(x)
        tops, ids = [], []
        for c in self.convs:
            logits = c(x)
            best = torch.argmax(logits, dim=1, keepdim=True)
            tops.append(torch.amax(logits, dim=1, keepdim=True))
            ids.append(best)
        return torch.cat(tops, dim=1), torch.cat(ids, dim=1)


def step_inputs(position):
    """The mask and rotary numbers for the token at `position`."""
    mask = torch.full((1, 1, 1, LENGTH), -10000.0)
    mask[..., LENGTH - 1 - position:] = 0.0
    inv = 1.0 / (10000000.0 ** (torch.arange(0, 64, 2, dtype=torch.float64) / 64))
    angles = (position * inv).float()
    both = torch.cat([angles, angles])
    return mask, both.cos().reshape(1, 1, 1, 64), both.sin().reshape(1, 1, 1, 64)
