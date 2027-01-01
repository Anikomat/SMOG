"""One-bit Fusion Pixel strike used on briefing props. Requires Pillow, fontTools and Brotli."""
from pathlib import Path
import io
import re
from PIL import Image, ImageDraw, ImageFont
from fontTools.ttLib import TTFont


ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / "godot/assets"
SOURCE = ROOT / "work/v46/fusion/fusion-pixel-12px-monospaced-zh_hans.ttf.woff2"


def strike():
    font = TTFont(SOURCE)
    font.flavor = None
    raw = io.BytesIO()
    font.save(raw)
    return ImageFont.truetype(io.BytesIO(raw.getvalue()), 12)


def generate(font):
    ids = sorted(set(map(int, re.findall(r"char id=(\d+)", (ASSETS / "field.fnt").read_text("utf8")))))
    height = ((len(ids) + 63) // 64) * 16
    coverage = Image.new("1", (1024, height))
    pen = ImageDraw.Draw(coverage)
    data = [
        'info face="SMOG Briefing" size=12 bold=0 italic=0 charset="" unicode=1 stretchH=100 smooth=0 aa=1 padding=0,0,0,0 spacing=0,0',
        f'common lineHeight=16 base=12 scaleW=1024 scaleH={height} pages=1 packed=0',
        'page id=0 file="briefing_type.png"',
        f'chars count={len(ids)}'
    ]
    for i, code in enumerate(ids):
        x, y = i % 64 * 16, i // 64 * 16
        width = round(font.getlength(chr(code)))
        pen.text((x, y + 12), chr(code), anchor="ls", fill=1, font=font)
        data.append(f"char id={code} x={x} y={y} width={width} height=16 xoffset=0 yoffset=0 xadvance={width} page=0 chnl=15")
    atlas = Image.new("RGBA", coverage.size, "white")
    atlas.putalpha(coverage.convert("L"))
    assert set(atlas.getchannel("A").getdata()) == {0, 255}
    atlas.save(ASSETS / "briefing_type.png")
    (ASSETS / "briefing.fnt").write_text("\n".join(data) + "\n", encoding="utf8", newline="\n")
    (ASSETS / "briefing_type.png.import").write_text('[remap]\n\nimporter="skip"\n', encoding="utf8")


if __name__ == "__main__":
    generate(strike())
