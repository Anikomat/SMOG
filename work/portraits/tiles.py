"""Inference, palette fitting and atlas assembly for the two native grids."""

import argparse
import hashlib
import json
import sys
from pathlib import Path

import numpy as np
import torch
import torch.nn.functional as F
from PIL import Image
from safetensors.torch import load_file

if __package__:
    from .direction import HUMAN, NAMES, SKY
    from .ink import LOCAL, WEIGHTS, Ink, load_guide, luma
else:
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from direction import HUMAN, NAMES, SKY
    from ink import LOCAL, WEIGHTS, Ink, load_guide, luma

SIZES = ((144, 82), (60, 34))


def guide(e, i):
    return load_guide(LOCAL / "input" / f"{e}_{i}_key.png")


def painted_mask(src, e, i, preview):
    pose = guide(e, i)
    path = LOCAL / "cutouts" / src.name
    if not path.exists() and preview:
        return pose
    assert path.stat().st_mtime_ns >= src.stat().st_mtime_ns, src
    alpha = load_guide(path)[:, 0:1]
    prior = pose[:, 3:4]
    overlap = torch.minimum(alpha, prior).sum() / torch.maximum(alpha, prior).sum().clamp(1)
    if overlap < 0.72:
        print("check pose", src.name, round(overlap.item(), 3))
    assert overlap > 0.47, (src, overlap.item())
    return refine(pose, alpha)


def refine(pose, alpha):
    # The original 3D matte decides only low-confidence fringe pixels.
    prior = pose[:, 3:4]
    estimate = alpha + (0.40 * alpha * (1.0 - alpha)) * (prior - 0.5)
    pose[:, 3:4] = estimate.clamp(0, 1)
    return pose


def blur(x, k=5):
    return F.avg_pool2d(x, k, stride=1, padding=k // 2, count_include_pad=False)


def sample(x, size):
    return F.interpolate(x, size=(size[1] * 4, size[0] * 4), mode="bilinear", antialias=True)


def palette(image, n, weight):
    """Reduce luminance error in the subject first. Never dither dark sky."""
    rgb = image[0].permute(1, 2, 0).contiguous().numpy()
    pixels = rgb.reshape(-1, 3)
    counts = np.asarray(weight[0, 0]).reshape(-1)
    points = pixels @ np.array([[0.27, 0.65, 0.08], [0.71, -0.71, 0], [0, -0.60, 0.60]], np.float32).T
    # Pick centres by luminance, then split highest-error cells by farthest
    # residual. A deterministic starting palette makes the atlases stable.
    centres = points[np.argsort(points[:, 0])[np.linspace(0, len(points) - 1, n // 2).astype(int)]]
    for it in range(13):
        d = (points**2).sum(1, keepdims=True) + (centres**2).sum(1) - 2 * (points @ centres.T)
        nearest = d.argmin(1)
        total = np.bincount(nearest, counts, minlength=len(centres))
        valid = total > 0
        mean = np.stack(
            [
                np.bincount(nearest, counts * x, minlength=len(centres)) / np.maximum(0.001, total)
                for x in points.T
            ],
            1,
        )
        if it < 5 and len(centres) < n:
            err = np.minimum(counts, 2.0) * d[np.arange(len(points)), nearest]
            far = err.argsort()[::-1]
            _, f = np.unique(nearest[far], return_index=True)
            add = far[np.sort(f)[: min(n - len(centres), n // 5)]]
            centres = np.concatenate((mean[valid], points[add])).astype(np.float32)
        else:
            centres = mean[valid].astype(np.float32)
    cols = np.stack(
        [np.bincount(nearest, counts * x, minlength=len(total)) / np.maximum(0.001, total) for x in pixels.T],
        1,
    )
    return Image.fromarray(np.rint(cols[nearest].reshape(rgb.shape) * 255).clip(0, 255).astype(np.uint8))


def tint(rgb, lum, gain):
    return (lum + (rgb - luma(rgb)) * gain).clamp(0.0, 1.0)


@torch.inference_mode()
def tile(net, source, key, size, e, i, *, influence=1.0, gain=1.0, offset=0.0, contrast=1.0, vivid=1.0):
    """Run the neural pass at the final pixel density, once per destination."""
    tiny = size[0] == 60

    def avg(x):
        return F.avg_pool2d(x, 4)

    s = sample(source, size)[:, :3]
    ref = sample(key, size)
    a = ref[:, 3:4]
    true = avg(a)
    base = avg(s)
    # Predict thin metal edges from the true object matte, including aerials
    # and barrels that a straight scale operation would otherwise discard.
    q = F.pixel_unshuffle(torch.cat((luma(s), a), 1), 4)
    logits, predicted = net(q)
    _, ink, inside = logits.softmax(1).split(1, 1)
    support = F.max_pool2d(true, 3, 1, 1)
    # Reduce the influence of the guide on human features and edited edges.
    amount = influence * (0.54 if i in HUMAN else 1.0)
    shape = (inside * 0.77 + true * 0.23) * amount + (1.0 - amount) * true
    obj = avg(s * a) / true.clamp(0.025)
    edge_aware = base + (obj - base) * (shape - true).clamp(0, 1) * 1.42
    fore = shape.clamp(0, 1)
    # Local contrast inside the subject, flatter distant colours outside.
    y = luma(edge_aware)
    high = (y - blur(y, 3)).clamp(-0.18, 0.18)
    mid = (y - blur(y, 7)).clamp(-0.25, 0.25)
    detail = (predicted - luma(base)).clamp(-0.21, 0.21) * (0.85 if tiny else 0.78)
    shade = y + detail * amount * inside + 0.42 * high + 0.24 * mid
    target = 0.474 if i not in SKY else 0.54
    avg_lum = (shade * fore).sum() / fore.sum().clamp(1)
    lift = (target - avg_lum).clamp(-0.08, 0.145)
    adj = ((shade - avg_lum) * contrast + avg_lum + lift) * gain + offset
    adj += 0.085 * (adj - 0.44)
    # Rim: suppress ink against dark ground and lift a cool reflected edge,
    # or add a deep ink stroke against clear sky. No opaque mask replacement.
    back = 0.50 + 0.71 * (luma(base) - 0.46)
    back = back * 0.67 + blur(back, 3) * 0.33
    back -= 0.038
    rim = ink * amount
    delta = blur(y, 5)
    back += rim * torch.where(delta > 0.39, -0.215, 0.12)
    shade = adj * fore + back * (1.0 - fore)
    # Preserve a narrow edge that crosses grass of the same brightness.
    # The upper face catches the sky while the underside stays in shadow.
    # Work on the two native grids to keep the lines exactly one pixel wide.
    if i not in HUMAN:
        up = F.pad(true, (0, 0, 1, 0), mode="replicate")[:, :, :-1]
        down = F.pad(true, (0, 0, 0, 1), mode="replicate")[:, :, 1:]
        thin = (1.0 - blur(true, 5) * 1.54).clamp(0.0, 1.0) * amount
        lit = ((true - up).relu() + 0.35 * (1.0 - support)).clamp(0, 1)
        ratio = (0.70 if tiny else 0.48) * thin * lit
        shade += (0.82 - shade) * ratio - 0.19 * thin * (true - down).relu()
        shade += rim * thin * 0.58 * (0.46 - delta)
        shade -= 0.15 * thin * rim * (up - true).relu()
        if i in (1, 2, 4, 9, 10, 11, 13, 14, 15, 19):
            # One continuous glint and a dark lower edge for long horizontal
            # protrusions only. A broken horizon can otherwise swallow them.
            step = 2 if tiny else 4
            above = F.pad(true, (0, 0, step, 0), mode="replicate")[:, :, :-step]
            below = F.pad(true, (0, 0, 0, step), mode="replicate")[:, :, step:]
            x = torch.arange(size[0])[None, None, None, :]
            rail = (x > size[0] * 0.545) & (above < 0.34) & (below < 0.34) & (true > 0.34)
            line = rail & (true > up) & (up <= 0.34)
            glint = F.pad(line, (0, 0, 0, 1))[:, :, 1:]
            shade = torch.where(glint, shade * 0.28 + 0.72 * 0.82, shade)
            shade = torch.where(line, shade * 0.23 + 0.77 * 0.095, shade)
            shade = torch.where(rail & ~line, shade * 0.59 + 0.41 * 0.18, shade)
    shade += (1.0 - support) * 0.009
    # A single print curve ties together the full spread without neutralising
    # the original bronze, grass, steel-blue or flesh tones.
    color = tint(edge_aware, shade, (1.22 + 0.13 * fore - 0.24 * (1.0 - fore)) * vivid)
    c0 = color.new_tensor([0.032, 0.065, 0.105])[None, :, None, None]
    c1 = color.new_tensor([1.0, 0.967, 0.858])[None, :, None, None]
    color = c0 + (c1 - c0) * color
    pick = 1.0 + fore * 1.45 + rim * 1.8 + high.abs() * 6
    return palette(color, 34 if tiny else 64, pick)


def network():
    path = WEIGHTS if WEIGHTS.exists() else LOCAL / "ink.safetensors"
    net = Ink()
    net.load_state_dict(load_file(str(path)))
    return net.eval()


def get_photo(e, i, allow_draft=False):
    # Only model-generated, reviewed photos enter the release.
    key = f"{e}_{i}"
    choice = ART.get(key, {})
    label = choice.get("version", "a")
    if label.startswith("@"):
        photo = LOCAL / "output" / ("edit_" + label[1:] + "_00001_.png")
    else:
        photo = LOCAL / "paintings" / f"photo_{label}_{key}.png"
    if allow_draft and not photo.exists():
        photo = LOCAL / "paintings" / f"layout_{label}_{key}.png"
        if not photo.exists():
            photo = LOCAL / "input" / (key + "_base.png")
    return photo, choice.get("tune", {})


def boards(preview=False, replay=False, slots=()):
    # A one-card revision should never force 71 new paintings. Keep other
    # tiles byte-identical to the game's current sheets and save a new copy.
    chosen = set(slots)
    allowed = {f"{e}_{i}" for e in range(3) for i in range(24)}
    if chosen and (not replay or not chosen <= allowed):
        raise ValueError("Use replay with slot names like 1_10 or 2_19.")
    net = network()
    dest = LOCAL / ("replay" if replay else "preview/godot/assets" if preview else "publish")
    if chosen:
        dest = dest / "partial"
    dest.mkdir(exist_ok=True, parents=True)
    cache = dest / "tiles" if replay else LOCAL / "tiles"
    cache.mkdir(exist_ok=True)
    sheet = [Image.new("RGB", (w * 6, h * 12)) for w, h in SIZES]
    if chosen:
        assets = Path(__file__).resolve().parents[2] / "godot/assets"
        for k, name in enumerate(("portraits", "chips")):
            with Image.open(assets / (name + ".png")) as original:
                assert original.size == sheet[k].size
                sheet[k] = original.convert("RGB")
    runs = []
    for e in range(3):
        for i in range(24):
            if chosen and f"{e}_{i}" not in chosen:
                continue
            src, opts = get_photo(e, i, preview)
            if replay:
                src = LOCAL / "paintings" / f"replay_source_{e}_{i}.png"
            source = load_guide(src)
            key = painted_mask(src, e, i, preview)
            hashes = []
            for k, (w, h) in enumerate(SIZES):
                result = tile(net, source, key, (w, h), e, i, **opts)
                assert len(result.getcolors(255)) >= 20
                result.save(cache / f"{e}_{i}_{w}.png")
                sheet[k].paste(result, (w * (i % 6), h * (e * 4 + i // 6)))
                hashes.append(hashlib.sha256(result.tobytes()).hexdigest())
            runs.append(
                dict(
                    slot=e * 24 + i,
                    name=NAMES[e][i],
                    source=src.name,
                    sha256=hashlib.sha256(src.read_bytes()).hexdigest(),
                    sizes=hashes,
                )
            )
    assert len(runs) == (len(chosen) if chosen else 72)
    if replay:
        selected = json.loads((Path(__file__).parent / "selection.json").read_bytes())["cards"]
        for item in runs:
            ref = selected[item["slot"]]
            assert ref["name"] == item["name"]
            print(
                ref["key"], "both grids exact" if item["sizes"] == ref["hashes"]["grids"] else "grids changed"
            )
    for k, name in enumerate(["portraits", "chips"]):
        assert len({x["sizes"][k] for x in runs}) == len(runs)
        sheet[k].save(dest / (name + ".png"), compress_level=9)
        print(name, sheet[k].size)
    if not preview:
        assert len({x["sha256"] for x in runs}) == len(runs)
        (dest / "results.json").write_text(json.dumps(runs, indent=2) + "\n", encoding="utf8")


ART = {
    "0_2": {"version": "c", "tune": {"contrast": 1.07, "gain": 1.02}},
    "0_8": {"version": "b"},
    "0_9": {"version": "r"},
    "0_14": {"version": "b"},
    "0_15": {"version": "a", "tune": {"contrast": 1.12, "gain": 1.02}},
    "0_17": {"version": "r"},
    "0_19": {"version": "r"},
    "0_20": {"version": "c"},
    "0_23": {"version": "r", "tune": {"contrast": 0.91}},
    "1_0": {"version": "@1_0a"},
    "1_1": {"version": "b"},
    "1_2": {"version": "@1_2a", "tune": {"contrast": 1.08, "gain": 1.03}},
    "1_6": {"version": "b", "tune": {"vivid": 0.9, "contrast": 0.96}},
    "1_10": {"version": "r", "tune": {"contrast": 1.06, "gain": 1.05}},
    "1_11": {"version": "b"},
    "1_18": {"version": "c"},
    "1_19": {"version": "r"},
    "1_20": {"version": "r"},
    "1_21": {"version": "@1_21a"},
    "1_22": {"version": "s", "tune": {"contrast": 1.01, "gain": 1.06}},
    "2_0": {"version": "r"},
    "2_1": {"version": "d"},
    "2_4": {"version": "d"},
    "2_6": {"version": "d"},
    "2_12": {"version": "d"},
    "2_14": {"version": "d"},
    "2_19": {"version": "r"},
    "2_20": {"version": "r", "tune": {"gain": 1.07, "contrast": 1.04}},
}

if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("mode", choices=["preview", "final", "replay"])
    parser.add_argument("slots", nargs="*", help="Replay only the named slots, e.g. 1_10")
    args = parser.parse_args()
    boards(args.mode == "preview", args.mode == "replay", args.slots)
