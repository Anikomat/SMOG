"""Prepare the exact selected prompts and validate images rendered by ComfyUI.

The companion workflows.cjs uses the local ComfyUI frontend to export the
editable graph, then re-imports it to verify all connections and widget values.
"""

import argparse
import hashlib
import shutil
import time

from PIL import Image
from paint import BASE, call, digest, graph, node, qwen
from studio import MANIFEST, read, save

CACHE = BASE / "workflows"
SOURCE = BASE / "library"
OUTPUT = BASE / "output"


def pipeline(row, quick):
    e, i = map(int, row["key"].split("_"))
    code = f"{70 + e * 10}s/{i + 1:02d}"
    prefix = "SMOG/" + code + "/"
    unit = f"{70 + e * 10}s / {i + 1:02d} / {row['name']}"
    if quick:
        flow = {"21": node("LoadImage", image="SMOG/" + code + ".png")}
    else:
        a, b = row["passes"]
        flow = graph(prefix + "layout", row["key"], **a)
        if flow["9"]["class_type"] == "EmptyLatentImage":
            del flow["4"]
        # Feed exactly what the two-step file workflow would load from the PNG.
        flow["13"] = node("SMOGPrintRGB", image=["11", 0])
        for original, step in qwen(prefix + "photo", "", **b).items():
            if original == "4":
                continue
            for link in step["inputs"].values():
                if isinstance(link, list):
                    link[0] = "13" if link[0] == "4" else str(13 + int(link[0]))
            flow[str(13 + int(original))] = step
    flow["23"] = node(
        "SMOGCardInk", photo=["21", 0], unit=unit, ink=1.0, exposure=1.0, contrast=1.0, saturation=1.0
    )
    for index, label in enumerate(("144", "60")):
        flow[str(24 + index)] = node("SaveImage", images=["23", index], filename_prefix=prefix + label)
    flow["26"] = node("PreviewImage", images=["23", 2])
    return flow


def prepare():
    data = []
    units = read(MANIFEST)["cards"]
    catalog = read(SOURCE / "cards.json")
    assert len(units) == len(catalog) == 72
    for row, card in zip(units, catalog, strict=True):
        assert card["name"] == row["name"] and row["key"] == f"{card['era']}_{card['role']}"
        full, quick = pipeline(row, False), pipeline(row, True)
        source = SOURCE / card["path"] / "photo.png"
        path = BASE / "input" / quick["21"]["inputs"]["image"]
        path.parent.mkdir(exist_ok=True, parents=True)
        if not path.exists():
            shutil.copyfile(source, path)
        assert digest(path) == row["hashes"]["source"] == digest(source), path
        for step in full.values():
            if step["class_type"] == "LoadImage":
                assert (BASE / "input" / step["inputs"]["image"]).is_file()
        data.append(dict(key=row["key"], path=card["path"], full=full, ink=quick))
    save(CACHE / "recipes.json", data)
    print("Ready", len(data), "sets")


def check(row, variant):
    path = CACHE / "roundtrip" / (row["key"] + "_" + variant + ".json")
    prompt = read(path)
    assert prompt == pipeline(row, variant == "ink"), path
    # Keep the workflow as saved. Only the QA run writes to another directory.
    for step in prompt.values():
        if step["class_type"] == "SaveImage":
            step["inputs"]["filename_prefix"] = "verify/" + step["inputs"]["filename_prefix"]
    start = time.monotonic()
    key = row["key"]
    ticket = call("prompt", {"prompt": prompt, "client_id": "smog-workflows"})["prompt_id"]
    while time.monotonic() - start < 720:
        data = call("history/" + ticket).get(ticket)
        if data:
            break
        time.sleep(0.18)
    else:
        raise TimeoutError(ticket)
    if not data["status"]["completed"]:
        raise RuntimeError(str(data["status"])[:700])
    result = {}
    for n in (["12", "22"] if variant == "full" else []) + ["24", "25"]:
        img = data["outputs"][n]["images"][0]
        file = OUTPUT / img["subfolder"] / img["filename"]
        assert file.resolve().is_relative_to(OUTPUT.resolve())
        with Image.open(file) as image:
            rgb = image.convert("RGB")
            actual = hashlib.sha256(rgb.tobytes()).hexdigest()
        if n in ("12", "22"):
            folder = read(SOURCE / "cards.json")[int(key[0]) * 24 + int(key[2:])]["path"]
            with Image.open(SOURCE / folder / ("control.png" if n == "12" else "photo.png")) as stored:
                expected = hashlib.sha256(stored.convert("RGB").tobytes()).hexdigest()
        else:
            expected = row["hashes"]["grids"][int(n) - 24]
        result[n] = dict(output=actual, same=actual == expected)
    save(CACHE / "proof" / f"{key}_{variant}.json", result)
    print(
        key,
        variant,
        "RGB match",
        [v["same"] for v in result.values()],
        round(time.monotonic() - start, 2),
        flush=True,
    )
    assert all(v["same"] for v in result.values()), (key, variant, result)


if __name__ == "__main__":
    cli = argparse.ArgumentParser()
    cli.add_argument("action", choices=("prepare", "ink", "full"))
    cli.add_argument("cards", nargs="*")
    args = cli.parse_args()
    if args.action == "prepare":
        prepare()
    else:
        rows = read(MANIFEST)["cards"]
        assert set(args.cards) <= {r["key"] for r in rows}
        for row in rows:
            if not args.cards or row["key"] in args.cards:
                check(row, args.action)
