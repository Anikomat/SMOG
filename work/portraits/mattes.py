"""Extract a matte from each painted frame, independently of the staging pose.

The second diffusion stage can shift a vehicle by a few pixels. Using the
original pose alone would draw a false outline around the shifted edges.
"""

import argparse
import time

import numpy as np
import onnxruntime as ort
from PIL import Image

if __package__:
    from .models import BASE, RELEASES, verify
else:
    from models import BASE, RELEASES, verify

FILE = BASE / "models" / RELEASES["mask"][2]
MATTES = BASE / "cutouts"


def start(threads):
    verify(FILE, RELEASES["mask"][3])
    opts = ort.SessionOptions()
    opts.enable_cpu_mem_arena = False
    opts.enable_mem_pattern = False
    opts.intra_op_num_threads = threads
    opts.inter_op_num_threads = 1
    opts.graph_optimization_level = ort.GraphOptimizationLevel.ORT_ENABLE_ALL
    session = ort.InferenceSession(str(FILE), opts, providers=["CPUExecutionProvider"])
    print(
        ort.__version__,
        [(x.name, x.shape, x.type) for x in session.get_inputs() + session.get_outputs()],
        flush=True,
    )
    return session


def infer(session, path):
    with Image.open(path) as raw:
        return foreground(session, raw, path.name)


def foreground(session, raw, label):
    normal = raw.convert("RGB").resize((1024, 1024), Image.Resampling.BILINEAR)
    src = np.asarray(normal, dtype="float32") / 255.0
    src = (src - np.array([0.485, 0.456, 0.406], np.float32)) / np.array([0.229, 0.224, 0.225], np.float32)
    x = np.ascontiguousarray(src.transpose(2, 0, 1)[None])
    pred = session.run(None, {session.get_inputs()[0].name: x})[0].squeeze()
    assert pred.shape == (1024, 1024) and np.isfinite(pred).all()
    if pred.min() < 0.0 or pred.max() > 1.0:
        pred = 1.0 / (1.0 + np.exp(-pred.clip(-20.0, 20.0)))
    mask = Image.fromarray(np.uint8((pred * 255.0).round())).resize(raw.size, Image.Resampling.LANCZOS)
    coverage = np.mean(np.asarray(mask) > 127)
    assert 0.035 < coverage < 0.915, (label, coverage)
    return mask


def sources():
    for path in (BASE / "paintings").glob("photo_*.png"):
        yield path
    for path in (BASE / "output").glob("edit_*.png"):
        yield path
    for path in (BASE / "paintings").glob("replay_source_*.png"):
        yield path


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("images", nargs="*")
    parser.add_argument("--threads", type=int, default=3)
    args = parser.parse_args()
    MATTES.mkdir(exist_ok=True)
    queue = [path for path in sorted(sources()) if not args.images or path.stem in args.images]
    if args.images:
        assert len(args.images) == len(queue)
    session = None
    for path in queue:
        output = MATTES / path.name
        if output.exists() and output.stat().st_mtime_ns >= path.stat().st_mtime_ns:
            continue
        if not session:
            session = start(args.threads)
        begin = time.monotonic()
        mask = infer(session, path)
        temp = output.with_suffix(".tmp")
        mask.save(temp, format="PNG")
        temp.replace(output)
        print(path.name, mask.getbbox(), round(time.monotonic() - begin, 2), "s", flush=True)


if __name__ == "__main__":
    main()
