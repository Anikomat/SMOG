"""Export actual game ticks from the cruise and allocation regression fixtures.

The old checkout needs only the sim and assets, not the new tests. The generated
scripts run outside both projects. Nothing is written into either game tree.
"""
import argparse
import json
from pathlib import Path
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]


def read(file):
    return file.read_text(encoding="utf-8-sig")


def extract(source, begin, end):
    start = source.index(begin)
    return source[start:source.index(end, start)]


def run(engine, project, script):
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp)
        (path / "sample.gd").write_text(script, encoding="utf-8")
        out = path / "data.json"
        cmd = [str(engine), "--headless", "--path", str(project),
               "--log-file", str(path / "sample.log"), "-s", (path / "sample.gd").as_posix(),
               "--", out.as_posix(), "--sim-serial"]
        process = subprocess.run(cmd, capture_output=True, timeout=90,
                                 creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
        log = (process.stdout + process.stderr).decode("utf-8", errors="replace")
        if process.returncode or "ERROR:" in log or "WARNING:" in log or not out.exists():
            raise RuntimeError(log)
        return json.loads(read(out))


def record(engine, before, current):
    tests = current / "tests"
    # Share the exact spawn, order and movement steps, even with an older
    # build which lacks the diagnostics added to the current project.
    road = read(tests / "cruise.gd")
    road = (road[:road.index("\tvar largest:=")] + read(HERE / "record_motion.gd.tpl"))
    earlier, now = [run(engine, branch, road) for branch in (before, current)]
    for trial in ("front", "lane"):
        assert earlier[trial]["frames"][0] == now[trial]["frames"][0]
        assert len(earlier[trial]["frames"]) == len(now[trial]["frames"]) == 241
    flags = read(tests / "frontage.gd")
    flag_case = read(tests / "allocation.gd")
    objective = (flags[:flags.index("func observation_and_clocks")] +
                 extract(flag_case, "func scenario(", "func count(") +
                 extract(flag_case, "func trial(", "\tfor t in 286:") +
                 read(HERE / "record_flags.gd.tpl"))
    left, right = run(engine, current, objective)
    assert left["frames"][0] == right["frames"][0]
    assert left["impact"] == right["impact"] > left["warning"] == right["warning"]
    assert left["capture"] > 0 and right["capture"] > 0
    assert left["destroyed"] > right["destroyed"] and left["peak"] > right["peak"]
    assert left["score"] > right["score"]
    for case in (left, right):
        assert len(case["frames"]) > case["impact"]
    return {"flag": [left, right], **{key: [earlier[key], now[key]] for key in ("front", "lane")}}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--before", required=True, type=Path)
    parser.add_argument("--project", default=ROOT / "godot", type=Path)
    parser.add_argument("--engine", type=Path, default=ROOT / "work/engine/Godot_v4.5.1-stable_win64_console.exe")
    parser.add_argument("--out", type=Path, default=ROOT / "outputs/SMOG-行军与占点复盘")
    args = parser.parse_args()
    data = record(args.engine, args.before, args.project)
    for case, pair in data.items():
        for details in pair:
            print(case, {k: v for k, v in details.items() if k != "frames"})
    script = json.dumps(data, ensure_ascii=False, allow_nan=False, separators=(",", ":")).replace("<", "\\u003C")
    args.out.mkdir(parents=True, exist_ok=True)
    template = read(HERE / "replay.html.in")
    assert template.count("@RECORDS@") == 1
    (args.out / "index.html").write_text(template.replace("@RECORDS@", script), encoding="utf-8")


if __name__ == "__main__":
    main()
