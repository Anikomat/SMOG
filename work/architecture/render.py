"""Encode the unlabelled map tour and the freight-yard firefight from Godot."""
import hashlib
import json
import shutil
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LOCAL = ROOT / "work/architecture/local/film"
DEST = ROOT / "outputs/街区与战损"
FRAMES, CLOSE, FPS = 960, 762, 30


def run():
    ffmpeg = shutil.which("ffmpeg") or next(
        (ROOT / "work/miniatures/deps/imageio_ffmpeg/binaries").glob("ffmpeg-*.exe")
    )
    command = [str(ffmpeg), "-nostdin", "-xerror", "-v", "error", "-threads", "2"]
    flags = getattr(subprocess, "CREATE_NO_WINDOW", 0) | getattr(subprocess, "BELOW_NORMAL_PRIORITY_CLASS", 0)
    evidence = json.loads((LOCAL / "encounter.json").read_text(encoding="utf8"))
    if evidence.get("frames") != FRAMES or not all(
        (LOCAL / "frames" / f"{i:04d}.jpg").is_file() for i in range(FRAMES)
    ):
        raise ValueError("Run res://tests/neighborhood.gd -- --world3d --record --capture first.")
    assert evidence["animations"] >= 3 and evidence["shots"] > 50
    DEST.mkdir(parents=True, exist_ok=True)
    rendered = LOCAL / "review.mp4"
    # The yard opens wide. Cut to a 2x pixel crop before contact, preserving
    # frame timing without interpolation or additional simulated motion.
    filters = (
        "[0:v]split=2[p][q];"
        f"[p]trim=end_frame={CLOSE},setpts=PTS-STARTPTS[a];"
        f"[q]trim=start_frame={CLOSE}:end_frame={FRAMES},setpts=PTS-STARTPTS,"
        "crop=640:360:354:106,scale=1280:720:flags=neighbor[b];"
        "[a][b]concat=n=2:v=1:a=0,format=yuv420p[finished]"
    )
    subprocess.run(
        command + [
            "-y", "-framerate", str(FPS), "-i", str(LOCAL / "frames/%04d.jpg"),
            "-filter_complex_threads", "2", "-filter_complex", filters, "-map", "[finished]",
            "-frames:v", str(FRAMES), "-r", str(FPS), "-an", "-c:v", "libx264",
            "-crf", "15", "-preset", "fast", "-g", "60", "-threads", "3",
            "-movflags", "+faststart", str(rendered)
        ], check=True, creationflags=flags
    )
    raw = subprocess.run(
        command + ["-i", str(rendered), "-map", "0:v:0", "-f", "framemd5", "-"],
        stdout=subprocess.PIPE, check=True, creationflags=flags
    ).stdout.decode()
    frames = [line.split(",") for line in raw.splitlines() if line and line[0] != "#"]
    hashes = [v[-1].strip() for v in frames]
    assert "1280x720" in raw and "1/30" in raw
    assert [int(v[2]) for v in frames] == list(range(FRAMES))
    assert len(set(hashes)) > FRAMES * .94
    report = dict(width=1280, height=720, frames=len(frames), fps=FPS, distinct=len(set(hashes)),
                  duration=len(frames) / FPS, bytes=rendered.stat().st_size,
                  sha256=hashlib.sha256(rendered.read_bytes()).hexdigest())
    (LOCAL / "record.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf8")
    rendered.replace(DEST / "SMOG-街区与战损.mp4")
    print(report)


if __name__ == "__main__":
    run()
