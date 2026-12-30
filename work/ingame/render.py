"""Encode the seven original Godot gameplay takes without overlays or audio."""

import hashlib
import json
import shutil
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LOCAL = ROOT / "work/ingame/local/reel"
FRAMES = 7 * 60 * 3


def main():
    ffmpeg = shutil.which("ffmpeg") or next(
        (ROOT / "work/miniatures/deps/imageio_ffmpeg/binaries").glob("ffmpeg-*.exe")
    )
    movie = ROOT / "outputs/持续战斗群/SMOG-河湾货场.mp4"
    movie.parent.mkdir(exist_ok=True, parents=True)
    rendered = LOCAL / "verified.mp4"
    if not all((LOCAL / "frames" / f"{i:04d}.jpg").is_file() for i in range(FRAMES)):
        raise ValueError("Missing frames. Run res://tests/formation_reel.gd -- --world3d --record first.")
    cmd = [str(ffmpeg), "-nostdin", "-v", "error", "-threads", "2"]
    flags = getattr(subprocess, "CREATE_NO_WINDOW", 0) | getattr(subprocess, "BELOW_NORMAL_PRIORITY_CLASS", 0)
    subprocess.run(
        cmd
        + [
            "-y",
            "-framerate",
            "30",
            "-i",
            str(LOCAL / "frames/%04d.jpg"),
            "-frames:v",
            str(FRAMES),
            "-an",
            "-c:v",
            "libx264",
            "-pix_fmt",
            "yuv420p",
            "-crf",
            "15",
            "-preset",
            "fast",
            "-g",
            "60",
            "-threads",
            "3",
            "-movflags",
            "+faststart",
            str(rendered),
        ],
        check=True,
        creationflags=flags,
    )
    raw = subprocess.run(
        cmd + ["-i", str(rendered), "-map", "0:v:0", "-f", "framemd5", "-"],
        check=True,
        stdout=subprocess.PIPE,
        creationflags=flags,
    ).stdout.decode()
    hashes = [line.split()[-1] for line in raw.splitlines() if line and line[0] != "#"]
    assert len(hashes) == FRAMES and len(set(hashes)) > FRAMES * 0.92
    assert "1440x900" in raw
    result = dict(
        frames=len(hashes),
        distinct=len(set(hashes)),
        width=1440,
        height=900,
        fps=30,
        duration=FRAMES // 30,
        size=rendered.stat().st_size,
        sha256=hashlib.sha256(rendered.read_bytes()).hexdigest(),
    )
    rendered.replace(movie)
    print(result)
    (LOCAL / "record.json").write_text(json.dumps(result, indent=2) + "\n", encoding="utf8")


if __name__ == "__main__":
    main()
