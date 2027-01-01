"""Build SMOG's 12px HUD bitmap atlas. Run with Python 3, Pillow and fonttools."""
import argparse
import hashlib
import io
import math
import struct
import sys
from pathlib import Path
from urllib.request import urlopen

HERE = Path(__file__).resolve().parent
CACHE = HERE / "fontcache"

PROJECT = HERE.parents[1] / "godot"
ASSETS = PROJECT / "assets"
UPSTREAM = "https://raw.githubusercontent.com/google/fonts/main/ofl/notosanssc/"


def fetch(name, path, digest):
    if path.exists():
        raw = path.read_bytes()
    else:
        raw = urlopen(UPSTREAM + name, timeout=120).read()
    if hashlib.sha256(raw).hexdigest() != digest:
        raise ValueError(f"Unexpected revision of {name}, check upstream font and licence.")
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(raw)
    return raw


def characters():
    chars = set(map(chr, range(32, 127)))
    chars.update("莫斯科中央广场连接住宅区与工业带，东岸桥梁控制横跨河道的公路。沙盘核尘能见度视野时长不限倍率画面调试战局设置视窗镶边投影量距蔓延联排公寓板式高楼砖塔住宅玻璃")
    # User-generated names and generative maps need more than today's UI.
    for hi in range(0xB0, 0xF8):
        for lo in range(0xA1, 0xFF):
            chars.update(bytes([hi, lo]).decode("gb2312", "ignore"))
    # The 3D mesh builders draw their own lettering from strokes and quads.
    # Only the HUD, scenes and simulation text need the field font.
    view = PROJECT / "view"
    ui = (p for p in view.rglob("*.gd") if not p.is_relative_to(view / "volume"))
    files = [*ui, *PROJECT.glob("sim/**/*.gd"),
             *PROJECT.glob("*.tscn"), *ASSETS.glob("*.json")]
    for path in sorted(files):
        chars.update(c for c in path.read_text(encoding="utf-8-sig") if ord(c) > 127 and c.isprintable())
    chars.update("％、，。！？：；「」“”‘’（）【】×→←↑↓−℃²™·…＋±–—⛶✕")
    return sorted(chars)


def glyph(ch, face):
    from PIL import Image, ImageDraw
    # Native metrics stay compatible with the 12/24 px console grid.
    narrow = ord(ch) < 127 or ch in "²·"
    width = 6 if narrow else 12
    cell = Image.new("L", (width, 16))
    if ch == " ":
        return cell
    if ch == "⛶":
        draw = ImageDraw.Draw(cell)
        for x in [1, 10]:
            for y in [2, 11]:
                draw.line([(x, y + (3 if y == 2 else -3)), (x, y),
                           (x + (3 if x == 1 else -3), y)], fill=255)
        return cell
    bitmap = Image.new("L", (100, 100))
    ImageDraw.Draw(bitmap).text((20, 70), "×" if ch == "✕" else ch, font=face,
                                fill=255, anchor="ls")
    box = bitmap.getbbox()
    if not box:
        raise ValueError(f"Blank glyph U+{ord(ch):04X}")
    bitmap = bitmap.crop(box)
    w = max(1, min(width, round(bitmap.width * (0.215 if narrow else .25))))
    h = max(1, min(14, round(bitmap.height * .25)))
    x = (width - w) // 2
    y = min(16 - h, max(0, round(12 + (box[1] - 70) * .25)))
    scaled = bitmap.resize((w, h), Image.Resampling.LANCZOS)
    cell.paste(scaled.point(lambda n: min(255, round(n * 1.16))), (x, y))
    return cell


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Verify the current atlas without rebuilding it")
    args = parser.parse_args()
    chars = characters()
    if args.check:
        lines = (ASSETS / "field.fnt").read_text(encoding="utf-8").splitlines()
        if 'face="SMOG Field SC"' not in lines[0]:
            raise ValueError("Wrong HUD font family")
        # Check the actual committed atlas using only the standard library.
        with (ASSETS / "glyphs.png").open("rb") as f:
            header = f.read(24)
        if not header.startswith(b"\x89PNG\r\n\x1a\n") or header[12:16] != b"IHDR":
            raise ValueError("Invalid HUD atlas")
        width, height = struct.unpack(">II", header[16:24])
        if f"scaleW={width} scaleH={height} " not in lines[1] or 'file="glyphs.png"' not in lines[2]:
            raise ValueError("Glyph atlas and font descriptor disagree")
        existing = {int(s.split()[1].split("=")[1]) for s in lines if s.startswith("char id=")}
        missing = [f"{c} U+{ord(c):04X}" for c in chars if ord(c) not in existing]
        if missing:
            raise ValueError(f"Missing from field.fnt: {missing}")
        print(f"SMOG Field SC: all {len(chars)} required characters mapped.")
        return
    sys.path.insert(0, str(CACHE / "py"))
    from PIL import Image, ImageFont
    from fontTools.ttLib import TTFont

    raw = fetch("NotoSansSC%5Bwght%5D.ttf", CACHE / "Source.ttf",
                "a3041811a78c361b1de50f953c805e0244951c21c5bd412f7232ef0d899af0da")
    fetch("OFL.txt", ASSETS / "LICENSES/NotoSansSC/OFL.txt",
          "1c05c68c34f9708415aada51f17e1b0092d2cea709bf4a94cd38114f9e73d7d9")
    cmap = TTFont(io.BytesIO(raw)).getBestCmap()
    missing = [f"{c} U+{ord(c):04X}" for c in chars if ord(c) not in cmap and c not in "⛶✕"]
    if missing:
        raise ValueError(f"Unmapped characters: {missing}")
    face = ImageFont.truetype(io.BytesIO(raw), 52, layout_engine=ImageFont.Layout.BASIC)
    face.set_variation_by_axes([535])
    height = math.ceil(len(chars) / 96) * 16
    alpha = Image.new("L", (1536, height))
    lines = [
        'info face="SMOG Field SC" size=12 bold=0 italic=0 charset="" unicode=1 stretchH=100 smooth=0 aa=1 padding=0,0,0,0 spacing=0,0',
        f"common lineHeight=16 base=13 scaleW=1536 scaleH={height} pages=1 packed=0",
        'page id=0 file="glyphs.png"', f"chars count={len(chars)}"]
    for i, ch in enumerate(chars):
        cell = glyph(ch, face)
        x, y = i % 96 * 16, i // 96 * 16
        alpha.paste(cell, (x, y))
        lines.append(f"char id={ord(ch)} x={x} y={y} width={cell.width} height=16 "
                     f"xoffset=0 yoffset=0 xadvance={cell.width} page=0 chnl=15")
    atlas = Image.new("RGBA", alpha.size, "white")
    atlas.putalpha(alpha)
    atlas.save(ASSETS / "glyphs.png", optimize=True)
    (ASSETS / "field.fnt").write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    print(f"SMOG Field SC: {len(chars)} glyphs, no missing characters.")


if __name__ == "__main__":
    main()
