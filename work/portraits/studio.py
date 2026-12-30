"""Collect final SMOG images and preserve the exact local ComfyUI recipes.

Collect after tiles.py final. Replay can rebuild only selected slots in a clean
checkout. The replay folder is deliberately separate from the curated images.
"""

import argparse
import json
import re
import shutil
from pathlib import Path

from direction import NAMES
from paint import BASE, digest, graph, qwen, render

HOME = Path(__file__).resolve().parent
MANIFEST = HOME / "selection.json"
PUBLISH = BASE / "publish"


def read(path):
    return json.loads(path.read_text(encoding="utf8"))


def save(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf8", newline="\n")


def raw(path):
    return read(path)["graph"]


def trace(entry):
    e, i = divmod(entry["slot"], 24)
    key = f"{e}_{i}"
    name = entry["source"]
    assert re.fullmatch(r"\w+\.png", name)
    if name.startswith("edit_"):
        label = name[5:-11]  # edit_1_0a_00001_.png
        second = read(BASE / ("edit_" + label + ".json"))
        image = BASE / "output" / name
    else:
        second = raw(BASE / "graphs" / (Path(name).stem + ".json"))
        image = BASE / "paintings" / name
    layout = second["4"]["inputs"]["image"]
    if layout.startswith("pilot_"):
        label = layout[6:-11]
        first = read(BASE / ("candidate.json" if label == "1_2a" else label + ".json"))
        art = BASE / "output" / layout
    else:
        assert layout.startswith("layout_"), layout
        art = BASE / "paintings" / layout
        first = raw(BASE / "graphs" / (art.stem + ".json"))
    assert image.is_file() and digest(image) == entry["sha256"]
    assert digest(art) == digest(BASE / "input" / layout)
    assert first["4"]["inputs"]["image"] == key + "_base.png"
    assert first["5"]["inputs"]["image"] == key + "_edges.png"
    return art, image, first, second


def recipe(entry):
    art, image, a, b = trace(entry)
    e, i = divmod(entry["slot"], 24)
    key = f"{e}_{i}"
    control = a["8"]["inputs"]
    sampler = a["10"]["inputs"]
    passes = [
        dict(
            pos=a["2"]["inputs"]["text"],
            seed=sampler["seed"],
            strength=control["strength"],
            denoise=sampler["denoise"],
            end=control["end_percent"],
            steps=sampler["steps"],
        ),
        dict(
            prompt=b["5"]["inputs"]["prompt"],
            seed=b["7"]["inputs"]["seed"],
            steps=b["7"]["inputs"]["steps"],
            resolution=b["5"]["inputs"]["resolution"],
        ),
    ]
    # Fail on any unrecorded change to loaders, samplers or negative prompts.
    assert graph(a["12"]["inputs"]["filename_prefix"], key, **passes[0]) == a
    assert qwen(b["9"]["inputs"]["filename_prefix"], art.name, **passes[1]) == b
    return dict(
        name=NAMES[e][i],
        key=key,
        passes=passes,
        hashes=dict(layout=digest(art), source=digest(image), grids=entry["sizes"]),
    )


def collect():
    entries = read(PUBLISH / "results.json")
    assert [x["slot"] for x in entries] == list(range(72))
    manifest = dict(version=1, network=digest(HOME / "ink.safetensors"), cards=[recipe(x) for x in entries])
    assert manifest["network"] == read(HOME / "training.json")["digest"]
    save(MANIFEST, manifest)
    print(MANIFEST.name, "contains", len(entries), "verified graph pairs")


def replay(only):
    recipes = read(MANIFEST)["cards"]
    if only:
        assert set(only) <= {r["key"] for r in recipes}
        recipes = [r for r in recipes if r["key"] in only]
    for phase in ("layout", "source"):
        for r in recipes:
            key = r["key"]
            label = f"replay_{phase}_{key}"
            if phase == "layout":
                pipeline = graph(label, key, **r["passes"][0])
            else:
                name = f"replay_layout_{key}.png"
                dst = BASE / "input" / name
                src = BASE / "paintings" / name
                if not dst.exists():
                    shutil.copyfile(src, dst)
                assert digest(src) == digest(dst)
                pipeline = qwen(label, name, **r["passes"][1])
            image = render(label, pipeline)
            # Different kernels, GPU or model versions may shift pixel values.
            print(key, phase, "exact" if digest(image) == r["hashes"][phase] else "changed")


if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("command", choices=["collect", "replay"])
    p.add_argument("only", nargs="*")
    args = p.parse_args()
    if args.command == "collect":
        collect()
    else:
        replay(args.only)
