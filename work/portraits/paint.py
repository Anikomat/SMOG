"""Two-stage local ComfyUI client. All references are SMOG's own assets."""

import argparse
import hashlib
import json
import shutil
import time
import urllib.error as error
import urllib.request as request
from pathlib import Path

from direction import HUMAN, SKY, describe

URL = "http://127.0.0.1:8193/"
BASE = Path(__file__).resolve().parent / "local"


def call(path, data=None):
    req = request.Request(
        URL + path,
        data=json.dumps(data).encode() if data is not None else None,
        headers={"Content-Type": "application/json"},
    )
    try:
        return json.load(request.urlopen(req, timeout=20))
    except error.HTTPError as exc:
        print(exc.read()[:620])
        raise


def node(name, **opts):
    return dict(class_type=name, inputs=opts)


def graph(name, src, pos, seed, strength, denoise, end=0.87, steps=25, weight="tiny"):
    neg = "text, lettering, watermark, label, border, badge, vector graphics, line drawing, video game screenshot, illustration, toy, scale model, miniature, pixel art, CGI, 3d render, duplicate vehicles, column of tanks, cropped, out of frame, blurry, night, oversaturated, low detail, fisheye, split screen"
    return {
        "1": node("CheckpointLoaderSimple", ckpt_name="sd_xl_base_1.0.safetensors"),
        "2": node("CLIPTextEncode", clip=["1", 1], text=pos),
        "3": node("CLIPTextEncode", clip=["1", 1], text=neg),
        "4": node("LoadImage", image=src + "_base.png"),
        "5": node("LoadImage", image=src + "_edges.png"),
        "6": node("Canny", image=["5", 0], low_threshold=0.16, high_threshold=0.36),
        "7": node("ControlNetLoader", control_net_name="canny-sdxl-" + weight + ".safetensors"),
        "8": node(
            "ControlNetApplyAdvanced",
            positive=["2", 0],
            negative=["3", 0],
            control_net=["7", 0],
            image=["6", 0],
            vae=["1", 2],
            strength=strength,
            start_percent=0.0,
            end_percent=end,
        ),
        "9": node("VAEEncode", pixels=["4", 0], vae=["1", 2])
        if denoise < 1
        else node("EmptyLatentImage", width=1024, height=576, batch_size=1),
        "10": node(
            "KSampler",
            model=["1", 0],
            positive=["8", 0],
            negative=["8", 1],
            latent_image=["9", 0],
            seed=seed,
            steps=steps,
            cfg=6.0,
            sampler_name="dpmpp_2m",
            scheduler="karras",
            denoise=denoise,
        ),
        "11": node("VAEDecode", samples=["10", 0], vae=["1", 2]),
        "12": node("SaveImage", images=["11", 0], filename_prefix=name),
    }


def qwen(name, source, prompt, seed, steps=20, resolution=0):
    return {
        "1": node(
            "UNETLoader", unet_name="qwen_image_2.1_turbo_int8_convrot.safetensors", weight_dtype="default"
        ),
        "2": node("CLIPLoader", clip_name="qwen3vl_8b_w4a8.safetensors", type="qwen_image", device="default"),
        "3": node("VAELoader", vae_name="qwen_image_2.1_vae_bf16.safetensors"),
        "4": node("LoadImage", image=source),
        "5": node(
            "TextEncodeQwenImage21",
            clip=["2", 0],
            vae=["3", 0],
            prompt=prompt,
            negative_prompt="",
            resolution=resolution,
            **{"images.image_1": ["4", 0]},
        ),
        "6": node("QwenImage21Cache", model=["1", 0], device="auto", dtype="default"),
        "7": node(
            "KSampler",
            model=["6", 0],
            positive=["5", 0],
            negative=["5", 1],
            latent_image=["5", 2],
            seed=seed,
            steps=steps,
            cfg=1.0,
            sampler_name="dpmpp_3m_sde",
            scheduler="exponential",
            denoise=1.0,
        ),
        "8": node("VAEDecode", samples=["7", 0], vae=["3", 0]),
        "9": node("SaveImage", images=["8", 0], filename_prefix=name),
    }


def digest(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


def render(label, g):
    info = BASE / "graphs" / (label + ".json")
    info.parent.mkdir(exist_ok=True)
    target = BASE / "paintings" / (label + ".png")
    target.parent.mkdir(exist_ok=True)
    sources = {n["inputs"]["image"] for n in g.values() if n["class_type"] == "LoadImage"}
    inputs = {name: digest(BASE / "input" / name) for name in sorted(sources)}
    if target.exists():
        old = json.loads(info.read_text(encoding="utf8"))
        assert old["graph"] == g and old["inputs"] == inputs and old["result"] == digest(target), label
        return target
    start = time.monotonic()
    ticket = call("prompt", {"prompt": g, "client_id": "smog-studio"})["prompt_id"]
    while True:
        time.sleep(1.0)
        record = call("history/" + ticket).get(ticket)
        if record:
            break
        if time.monotonic() - start > 720:
            raise TimeoutError(ticket)
    if not record["status"]["completed"]:
        raise RuntimeError(str(record["status"])[:620])
    out = next(iter(record["outputs"].values()))["images"][0]
    src = BASE / "output" / out["subfolder"] / out["filename"]
    assert src.resolve().is_relative_to((BASE / "output").resolve())
    data = dict(inputs=inputs, graph=g, result=digest(src), duration=round(time.monotonic() - start, 2))
    info.write_text(json.dumps(data, indent=2) + "\n", encoding="utf8")
    shutil.copyfile(src, target)
    print(label, data["duration"], data["result"][:12], flush=True)
    return target


def batch(code, phase, cards, variant=0):
    for e, i in cards:
        tag = f"{code}_{e}_{i}"
        seed = 3100033 + 61 * i + 137 * e + 20011 * variant
        base, edit = describe(e, i)
        if phase == "layout":
            animal = i in HUMAN
            strength = 0.71 if animal else (0.88 if i in SKY else 0.82)
            denoise = 0.94 if animal else (0.92 if i in SKY else 1.0)
            end = 0.73 if animal else 0.79
            if variant % 3 == 1:
                strength += 0.11
                denoise = 0.91
                end = 0.84
            elif variant % 3 == 2:
                strength -= 0.095
                denoise = 1.0
                end = 0.68
            g = graph("layout_" + tag, f"{e}_{i}", base, seed, strength, denoise, end, steps=26)
            render("layout_" + tag, g)
        elif phase == "photo":
            source = BASE / "paintings" / ("layout_" + tag + ".png")
            local = BASE / "input" / source.name
            if not local.exists():
                shutil.copyfile(source, local)
            assert digest(source) == digest(local)
            g = qwen("photo_" + tag, source.name, edit, seed + 32057, 22)
            render("photo_" + tag, g)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("code")
    parser.add_argument("--phase", choices=["both", "layout", "photo"], default="both")
    parser.add_argument("--variant", type=int, default=0)
    parser.add_argument("--port", type=int, default=8193)
    parser.add_argument("--select", nargs="*")
    args = parser.parse_args()
    URL = f"http://127.0.0.1:{args.port}/"
    assert args.code.isalnum()
    items = [(e, i) for e in (1, 0, 2) for i in range(24)]
    if args.select:
        requested = [tuple(map(int, name.split("_"))) for name in args.select]
        assert set(requested) <= set(items)
        items = requested
    for step in ["layout", "photo"] if args.phase == "both" else [args.phase]:
        batch(args.code, step, items, args.variant)
