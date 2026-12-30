"""Train SMOG's edge and shade network on independently rendered pixel grids.

The network sees 4x4 continuous light and subpixel silhouette samples per
output pixel. It learns ink and foreground coverage, and how to redistribute
light into highlights and shadows. One set of convolution weights serves both
in-game sizes. No diffusion weights are needed to use the finished atlases.
"""

import argparse
import hashlib
import json
import random
import time
from pathlib import Path

import numpy as np
import torch
import torch.nn as nn
import torch.nn.functional as F
from PIL import Image
from safetensors.torch import save_file

ROOT = Path(__file__).resolve().parent
LOCAL = ROOT / "local"
PAIRS = LOCAL / "pairs"
WEIGHTS = ROOT / "ink.safetensors"
SCALE = 4
SEED = 7831150
# A workflow imports this module into an already initialized ComfyUI worker.
if not __package__:
    torch.set_num_threads(2)
    torch.set_num_interop_threads(1)


def luma(x):
    return x[:, 0:1] * 0.269 + x[:, 1:2] * 0.648 + x[:, 2:3] * 0.083


class Ink(nn.Module):
    def __init__(self):
        super().__init__()
        self.head = nn.Sequential(nn.Conv2d(32, 32, 1), nn.SiLU(), nn.Conv2d(32, 24, 1), nn.SiLU())
        self.surround = nn.Sequential(
            nn.Conv2d(24, 24, 3, padding=1), nn.SiLU(), nn.Conv2d(24, 24, 3, padding=1)
        )
        self.predict = nn.Sequential(nn.SiLU(), nn.Conv2d(24, 4, 1))

    def forward(self, x):
        f = self.head(x * 2 - 1)
        score = self.predict(f + self.surround(f))
        # Keep a bounded residual around the input so palette shifts cannot
        # turn an aluminium panel green or erase the colour of the sky.
        shade = x[:, :16].mean(1, keepdim=True) + 0.38 * score[:, 3:4].tanh()
        return score[:, :3], shade


def load_guide(path):
    with Image.open(path) as img:
        x = torch.from_numpy(np.array(img.convert("RGBA"), copy=True)).float() / 255
    return x.permute(2, 0, 1).unsqueeze(0)


def pair(entry):
    def get(suffix):
        x = load_guide(PAIRS / (entry["key"] + "_" + suffix + ".png"))
        return luma(x), x[:, 3:4]

    high, a = get("x")
    low, cover = get("y")
    # Ignore the guide's outer outline when measuring physical occupancy.
    bucket = (cover > 0.1).long() + (cover > 0.96).long()
    samples = F.pixel_unshuffle(torch.cat((high, (a > 0.96).float()), 1), SCALE)
    data = torch.cat((samples, low, bucket.float()), 1).squeeze(0)
    assert data.shape == (34, entry["h"], entry["w"])
    return data.contiguous()


def batches(data, count=20, size=22):
    patches = []
    for entry in random.choices(data, k=count):
        _, h, w = entry.shape
        y = random.randrange(h - size + 1)
        x = random.randrange(w - size + 1)
        patches.append(entry[:, y : y + size, x : x + size])
    x = torch.stack(patches)
    signal, a, target, bucket = x[:, :16], x[:, 16:32], x[:, 32:33], x[:, 33].long()

    # New illumination, texture and background each pass. The target is the
    # subpixel-aware low resolution 3D render, never a filtered copy of x.
    def rng():
        return torch.rand(count, 1, 1, 1)

    gain = 0.73 + 1.0 * rng()
    lift = rng() * 0.19 - 0.058
    floor = 0.13 + 0.75 * rng()
    bg = floor + 0.18 * F.interpolate(torch.rand(count, 1, 3, 3) - 0.5, size=(size, size), mode="bilinear")
    noise = torch.randn_like(signal) * (0.024 + 0.082 * rng())
    light = signal * gain + lift + noise
    flat = (a * light + (1.0 - a) * bg).clamp(0, 1)
    coverage = (a + 0.09 * torch.randn_like(a)).clamp(0, 1)
    result = torch.where(
        bucket[:, None] == 2,
        target * gain + lift,
        torch.where(bucket[:, None] == 1, 0.096 * gain + lift * 0.36, bg),
    ).clamp(0.01, 0.99)
    return torch.cat((flat, coverage), 1), bucket, result


def differences(x):
    return x[:, :, 1:] - x[:, :, :-1], x[:, :, :, 1:] - x[:, :, :, :-1]


def evaluate(model, data):
    errors = []
    confusion = torch.zeros((3, 3), dtype=torch.long)
    for raw in data:
        foreground = raw[16:32][None]
        light = foreground * raw[:16][None] + (1.0 - foreground) * 0.73
        x = torch.cat((light, foreground), 1)
        mask, shade = model(x)
        labels = raw[33].long()
        pred = mask[0].argmax(0)
        confusion += torch.bincount((labels * 3 + pred).flatten(), minlength=9).reshape(3, 3)
        signal = raw[32]
        # Report separate error for rendered foreground, excluding ink/sky.
        area = labels == 2
        errors.append(
            [
                (elem[area] - signal[area]).abs().mean().item()
                for elem in (light.mean(1)[0], shade[0, 0].clamp(0, 1))
            ]
        )
    iou = confusion.diag() / (confusion.sum(0) + confusion.sum(1) - confusion.diag())
    return dict(
        views=len(data),
        gridAccuracy=round(float(confusion.diag().sum() / confusion.sum()), 5),
        iou=[round(float(t), 5) for t in iou],
        mae=[round(t, 6) for t in np.mean(errors, axis=0).tolist()],
    )


def train(count, device):
    random.seed(SEED)
    np.random.seed(SEED)
    torch.manual_seed(SEED)
    start = time.monotonic()
    index = json.loads((PAIRS / "pairs.json").read_text())
    examples = [pair(row) for row in index if not row["holdout"]]
    hold = [pair(row) for row in index if row["holdout"]]
    print("grids", len(examples), len(hold), flush=True)
    model = Ink().to(device)
    weights = torch.tensor([0.66, 1.84, 1.18], device=device)
    opt = torch.optim.AdamW(model.parameters(), lr=0.0028, weight_decay=0.001)
    schedule = torch.optim.lr_scheduler.OneCycleLR(
        opt, 0.004, epochs=1, steps_per_epoch=count, pct_start=0.094
    )
    for step in range(count):
        x, labels, goal = [v.to(device) for v in batches(examples)]
        scores, out = model(x)
        strength = 0.35 + 1.65 * (labels[:, None] > 0)
        fit = (F.smooth_l1_loss(out, goal, reduction="none", beta=0.055) * strength).mean()
        contour = F.cross_entropy(scores, labels, weight=weights)
        edge = sum((p - t).abs().mean() for p, t in zip(differences(out), differences(goal), strict=True))
        loss = fit + edge * 0.43 + contour * 0.15
        opt.zero_grad(set_to_none=True)
        loss.backward()
        torch.nn.utils.clip_grad_norm_(model.parameters(), 1.3)
        opt.step()
        schedule.step()
        if step == 0 or (step + 1) % 200 == 0:
            print(
                step + 1,
                "loss",
                round(float(loss.detach()), 5),
                "s",
                round(time.monotonic() - start, 1),
                flush=True,
            )
    model.eval().cpu()
    with torch.inference_mode():
        result = evaluate(model, hold)
    filename = LOCAL / "ink.safetensors"
    save_file(model.state_dict(), str(filename), metadata={"family": "smog-ink-v1", "grids": "60x34,144x82"})
    doc = dict(
        seed=SEED,
        steps=count,
        examples=len(examples),
        unseen=sorted({r["id"] for r in index if r["holdout"]}),
        pixels=sum(r["w"] * r["h"] for r in index if not r["holdout"]),
        parameters=sum(p.numel() for p in model.parameters()),
        digest=hashlib.sha256(filename.read_bytes()).hexdigest(),
        test=result,
    )
    (LOCAL / "network.json").write_text(json.dumps(doc, indent=2) + "\n", encoding="utf8")
    print(doc, flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--steps", type=int, default=2200)
    parser.add_argument("--device", default="cpu")
    a = parser.parse_args()
    train(a.steps, a.device)
