"""Local SMOG nodes for the optional ComfyUI editor. See serve.ps1 -Editor."""

from functools import lru_cache

import numpy as np
import torch
from PIL import Image

from . import mattes, tiles
from .direction import NAMES

CARDS = {
    f"{70 + e * 10}s / {i + 1:02d} / {name}": (e, i)
    for e, row in enumerate(NAMES)
    for i, name in enumerate(row)
}


def rgb8(batch):
    # Match Comfy's PNG export, including truncation of sub-byte values.
    return np.clip(255.0 * batch[..., :3].detach().cpu().numpy(), 0, 255).astype(np.uint8)


def tensor(pil):
    return torch.from_numpy(np.array(pil, copy=True)).float() / 255.0


@lru_cache(maxsize=1)
def models():
    return mattes.start(3), tiles.network()


class Print:
    """Keep the 8-bit boundary of the original two-pass production process."""

    CATEGORY = "SMOG"
    FUNCTION = "develop"
    RETURN_TYPES = ("IMAGE",)
    RETURN_NAMES = ("print",)

    @classmethod
    def INPUT_TYPES(cls):
        return {"required": {"image": ("IMAGE",)}}

    def develop(self, image):
        return (torch.from_numpy(rgb8(image)).float() / 255.0,)


class Ink:
    CATEGORY = "SMOG"
    FUNCTION = "draw"
    RETURN_TYPES = ("IMAGE", "IMAGE", "IMAGE", "MASK")
    RETURN_NAMES = ("144 x 82", "60 x 34", "review", "foreground")
    DESCRIPTION = (
        "Generate two independent SMOG card sizes. The review is enlarged with nearest-neighbor sampling."
    )

    @classmethod
    def INPUT_TYPES(cls):
        def slider(low, high):
            return ("FLOAT", {"default": 1.0, "min": low, "max": high, "step": 0.01})

        return {
            "required": {
                "photo": ("IMAGE",),
                "unit": (list(CARDS),),
                "ink": slider(0, 1.5),
                "exposure": slider(0.6, 1.5),
                "contrast": slider(0.5, 1.6),
                "saturation": slider(0, 1.8),
            }
        }

    @torch.inference_mode()
    def draw(self, photo, unit, ink, exposure, contrast, saturation):
        e, i = CARDS[unit]
        segment, net = models()
        adjust = tiles.ART.get(f"{e}_{i}", {}).get("tune", {})
        dials = dict(influence=ink, gain=exposure, contrast=contrast, vivid=saturation)
        for key, value in adjust.items():
            dials[key] = dials.get(key, 1.0) * value
        results = []
        for frame in rgb8(photo):
            art = Image.fromarray(frame)
            if art.size != (1024, 576):
                raise ValueError(
                    "SMOG uses 1024 x 576 source artwork. Crop or scale the supplied image before the ink node."
                )
            src = tensor(art).permute(2, 0, 1)[None]
            matte = tensor(mattes.foreground(segment, art, unit))
            alpha = matte[None, None]
            pose = tiles.guide(e, i)
            prior = pose[:, 3:4]
            score = torch.minimum(alpha, prior).sum() / torch.maximum(alpha, prior).sum().clamp(1)
            if score > 0.47:
                key = tiles.refine(pose, alpha)
            else:
                # A restaged subject may have little in common with its initial pose.
                key = torch.cat([src, alpha], 1)
            big, small = [tiles.tile(net, src, key, s, e, i, **dials) for s in tiles.SIZES]
            proof = Image.new("RGB", (1008, 368), (7, 19, 27))
            for icon, factor, left in ((big, 4, 24), (small, 6, 624)):
                enlarged = icon.resize((icon.width * factor, icon.height * factor), Image.Resampling.NEAREST)
                proof.paste(enlarged, (left, (proof.height - enlarged.height) // 2))
            results.append((tensor(big), tensor(small), tensor(proof), matte))
        return tuple(torch.stack(col) for col in zip(*results, strict=True))


NODE_CLASS_MAPPINGS = {"SMOGPrintRGB": Print, "SMOGCardInk": Ink}
NODE_DISPLAY_NAME_MAPPINGS = {"SMOGPrintRGB": "SMOG · RGB 8", "SMOGCardInk": "SMOG · Pixel cards"}
