"""Encode native Godot frames, then check every decoded time stamp and cut."""
import hashlib
import json
import shutil
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LOCAL = ROOT / 'work/ground/local/reel'
DEST = ROOT / 'outputs/地表细节'
FLAGS = getattr(subprocess, 'CREATE_NO_WINDOW', 0) | getattr(subprocess, 'BELOW_NORMAL_PRIORITY_CLASS', 0)


def main():
    ffmpeg = shutil.which('ffmpeg') or next(
        (ROOT / 'work/miniatures/deps/imageio_ffmpeg/binaries').glob('ffmpeg-*.exe'))
    command = [str(ffmpeg), '-v', 'error', '-xerror', '-nostdin', '-threads', '3']
    meta = json.loads((LOCAL / 'record.json').read_text(encoding='utf-8'))
    count, rate = int(meta['frames']), int(meta['fps'])
    assert (count, rate) == (810, 30)
    assert [entry['frame'] for entry in meta['shots']] == list(range(0, count, 90))
    assert sum(entry['distance'] > 0 for entry in meta['shots']) == 3
    assert all((LOCAL / 'frames' / f'{index:04}.jpg').is_file() for index in range(count))
    clip = LOCAL / 'tour.mp4'
    subprocess.run(command + [
        '-y', '-framerate', str(rate), '-i', str(LOCAL / 'frames/%04d.jpg'),
        '-frames:v', str(count), '-an', '-vf', 'scale=in_range=full:out_range=tv:out_color_matrix=bt709,format=yuv420p',
        '-colorspace', 'bt709', '-color_primaries', 'bt709', '-color_trc', 'bt709',
        '-c:v', 'libx264', '-crf', '14', '-g', '90', '-preset', 'fast', '-threads', '4',
        '-movflags', '+faststart', str(clip)], check=True, creationflags=FLAGS)
    audit = subprocess.run(command + ['-i', str(clip), '-map', '0:v:0', '-f', 'framemd5', '-'],
                           stdout=subprocess.PIPE, check=True, creationflags=FLAGS).stdout.decode()
    assert '1280x720' in audit and '1/30' in audit
    frames = [line.split(',') for line in audit.splitlines() if line and line[0] != '#']
    assert [int(row[2]) for row in frames] == list(range(count))
    distinct = len({v[-1].strip() for v in frames})
    assert distinct > count * .98
    info = dict(seconds=count / rate, frames=count, fps=rate, distinct=distinct, bytes=clip.stat().st_size,
                sha256=hashlib.sha256(clip.read_bytes()).hexdigest())
    (LOCAL / 'audit.json').write_text(json.dumps(info, indent=2) + '\n', encoding='utf-8')
    DEST.mkdir(parents=True, exist_ok=True)
    clip.replace(DEST / 'SMOG-近景地表.mp4')
    print(info)


if __name__ == '__main__':
    main()
