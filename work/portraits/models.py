"""Local weights only. Keep the user's ComfyUI installation untouched."""

import hashlib
import os
import sys
from pathlib import Path
from urllib.request import urlopen

BASE = Path(__file__).resolve().parent / "local"
WEIGHTS = BASE / "models" / "controlnet"
RELEASES = {
    "tiny": (
        "diffusers/controlnet-canny-sdxl-1.0-small",
        "edd85f64c5f87dfb6d73762949d9daca16389518",
        "diffusion_pytorch_model.fp16.safetensors",
        "fde4888a5f0a5648118991cc50e0ac4d60a2356dbaddf5e0649dd69c1119a2f9",
    ),
    "mask": (
        "AssetFurnace/birefnet-lite-onnx",
        "7d8f1d2b2bb8ece3c6feeefc1a10682fd5de53b0",
        "birefnet-lite-1024.onnx",
        "a97176abb6fe55525b11113bf5bead5a9b5866b2c0d4ac058186cabb86cadfff",
    ),
}


def verify(file, sha):
    with file.open("rb") as fh:
        if hashlib.file_digest(fh, "sha256").hexdigest() != sha:
            raise ValueError("Unexpected digest: " + file.name)


def prepare(kind):
    repo, commit, src, sha = RELEASES[kind]
    WEIGHTS.mkdir(parents=True, exist_ok=True)
    if kind == "tiny":
        dest = WEIGHTS / f"canny-sdxl-{kind}.safetensors"
    else:
        dest = BASE / "models" / src
    if not dest.exists():
        tmp = dest.with_suffix(".partial")
        url = f"https://huggingface.co/{repo}/resolve/{commit}/{src}"
        with urlopen(url, timeout=120) as source, tmp.open("wb") as target:
            while data := source.read(1024**2):
                target.write(data)
                if target.tell() % (32 * 1024**2) == 0:
                    print(kind, target.tell() // 1024**2, "MiB", flush=True)
        verify(tmp, sha)
        os.replace(tmp, dest)
    verify(dest, sha)
    print(repo, dest.name, dest.stat().st_size, sha, flush=True)


if __name__ == "__main__":
    for name in sys.argv[1:] or ["tiny", "mask"]:
        prepare(name)
