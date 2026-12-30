"""Layered Photoshop sources, native sprite sheets and catalogue images.

Run with psd-tools 1.29 and Pillow. Neither is needed for play.
"""

import hashlib
import re
import shutil

from PIL import Image
from psd_tools import PSDImage
from psd_tools.api.layers import PixelLayer
from psd_tools.constants import Compression
from studio import BASE, MANIFEST, PUBLISH, digest, read, save, trace

GRIDS = (("portraits", 144, 82), ("chips", 60, 34))
LIBRARY = BASE / "library"


def rgb(path):
    with Image.open(path) as image:
        return image.convert("RGB")


def checksum(im):
    return hashlib.sha256(im.convert("RGB").tobytes()).hexdigest()


def put(doc, image, name, x=0, y=0, visible=True):
    layer = PixelLayer.frompil(image, doc, name=name, left=x, top=y, compression=Compression.RLE)
    layer.visible = visible
    return layer


def write_check(doc, preview, dest):
    # All documents already have an exact, known RGB composite from frompil.
    # Keep it to preserve the discrete palette, without colour management.
    target = dest.with_suffix(".partial")
    with target.open("wb") as stream:
        doc.low_level.write(stream)
    psd = PSDImage.open(target)
    assert rgb(target).tobytes() == preview.tobytes(), dest
    assert psd.size == preview.size and len(psd) == len(doc)
    assert [p.name for p in psd] == [p.name for p in doc]
    assert [p.visible for p in psd] == [p.visible for p in doc]
    assert [p.bbox for p in psd] == [p.bbox for p in doc]
    target.replace(dest)
    return psd


def save_card(entry):
    e, i = divmod(entry["slot"], 24)
    key = f"{e}_{i}"
    parts = [str(70 + 10 * e) + "s", f"{i + 1:02d}-{entry['name']}"]
    assert re.fullmatch(r"[A-Za-z0-9+-]+", parts[1])
    dest = LIBRARY.joinpath(*parts)
    dest.mkdir(exist_ok=True, parents=True)
    art, src, _, _ = trace(entry)
    guide = BASE / "input" / (key + "_key.png")
    with Image.open(guide) as file:
        pose = file.convert("RGBA")
    hero = rgb(src)
    assert hero.size == pose.size == (1024, 576)
    psd = PSDImage.frompil(hero)
    # For the RGB document the alpha channel becomes an editable mask.
    put(psd, pose, "01   Staging  /  silhouette guide", visible=False)
    put(psd, rgb(art), "02   SDXL  /  Canny ControlNet", visible=False)
    put(psd, hero, "03   " + entry["name"] + "  /  photo")
    subject = hero.copy()
    with Image.open(BASE / "cutouts" / src.name) as mask:
        subject.putalpha(mask.convert("L"))
    put(psd, subject, "04   Subject  /  editable mask", visible=False)
    subject.save(dest / "subject.png", compress_level=4)
    sprites = []
    for j, (name, w, h) in enumerate(GRIDS):
        path = BASE / "tiles" / f"{key}_{w}.png"
        tile = rgb(path)
        assert tile.size == (w, h)
        assert checksum(tile) == entry["sizes"][j]
        sprites.append(tile)
        put(psd, tile, f"0{j + 5}   {name}  /  native  {w} x {h}", (1024 - w) // 2, (576 - h) // 2, False)
        shutil.copyfile(path, dest / (str(w) + ".png"))
    # The exact source and the control stages remain available without Photoshop.
    for title, path in [("guide", guide), ("control", art), ("photo", src)]:
        shutil.copyfile(path, dest / (title + ".png"))
    z = write_check(psd, hero, dest / "source.psd")
    assert z[0].has_mask() and z[0].mask.topil().tobytes() == pose.getchannel("A").tobytes()
    assert z[1].topil().convert("RGB").tobytes() == rgb(art).tobytes()
    assert z[3].has_mask() and z[3].mask.topil().tobytes() == subject.getchannel("A").tobytes()
    for layer, image in zip(list(z)[2:], [hero, hero] + sprites, strict=True):
        assert checksum(layer.topil()) == checksum(image)
    return dict(
        name=entry["name"], era=e, role=i, path="/".join(parts) + "/", psd=digest(dest / "source.psd")
    )


def save_sheet(entries, key, w, h):
    picture = PUBLISH / (key + ".png")
    sheet = rgb(picture)
    assert sheet.size == (6 * w, 12 * h)
    psd = PSDImage.frompil(sheet)
    for item in entries:
        i = item["role"]
        e = item["era"]
        tile = rgb(LIBRARY / item["path"] / (str(w) + ".png"))
        put(psd, tile, f"{70 + 10 * e}s  {i + 1:02d}  {item['name']}", w * (i % 6), h * (4 * e + i // 6))
    packed = write_check(psd, sheet, LIBRARY / (key + ".psd"))
    rebuilt = Image.new("RGB", sheet.size)
    assert len(packed) == 72
    for lay in packed:
        assert lay.visible and lay.size == (w, h)
        rebuilt.paste(lay.topil().convert("RGB"), (lay.left, lay.top))
    assert rebuilt.tobytes() == sheet.tobytes()
    shutil.copyfile(picture, LIBRARY / (key + ".png"))
    print(key, "72 Photoshop layers match PNG atlas, pixel for pixel.")


def main():
    records = read(PUBLISH / "results.json")
    manifest = read(MANIFEST)
    assert len(manifest["cards"]) == len(records) == 72
    catalog = []
    for card, r in zip(manifest["cards"], records, strict=True):
        assert r["slot"] == len(catalog) and r["name"] == card["name"]
        assert card["hashes"]["grids"] == r["sizes"]
        assert card["hashes"]["source"] == r["sha256"]
        catalog.append(save_card(r))
        print(len(catalog), r["name"], "verified", flush=True)
    for args in GRIDS:
        save_sheet(catalog, *args)
    save(LIBRARY / "cards.json", catalog)


if __name__ == "__main__":
    main()
