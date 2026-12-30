"""Compare automatic departure timers in isolated headless game projects."""

import argparse
import concurrent.futures
import hashlib
import json
import os
import shutil
import subprocess

from episodes import ENGINE, GAME, LOCAL, snapshot
from results import compare_pace

ORIGINAL = "if joining_fight: pause=80 if g.tempo==Group.Tempo.CAREFUL else 35"
ALTERNATIVE = "if g.staged==1 and g.size>=4 and g.mode in [b.ADVANCE,b.COLUMN]: pause=75 if g.tempo==Group.Tempo.CAREFUL else 30"
SETTINGS = {"base": "", "combat": ORIGINAL, "fixed": ALTERNATIVE}


def simulate(base, variant):
    case = base / variant
    project = snapshot(case)
    shutil.copyfile(GAME / "tests/contact_waves.gd", project / "tests/contact_waves.gd")
    code = project / "sim/reinforcements.gd"
    text = code.read_text(encoding="utf8")
    if text.count(ORIGINAL) != 1:
        raise ValueError("Review the in-game assembly rules before running this comparison")
    if variant != "combat":
        code.write_text(text.replace(ORIGINAL, SETTINGS[variant]), encoding="utf8", newline="\n")
    options = os.environ.copy()
    for key in ("APPDATA", "LOCALAPPDATA"):
        folder = case / key
        folder.mkdir()
        options[key] = str(folder)
    args = [
        str(ENGINE),
        "--headless",
        "--path",
        str(project),
        "--log-file",
        str(case / "run.log"),
        "--script",
        "res://tests/contact_waves.gd",
        "--",
        "--full",
    ]
    flags = getattr(subprocess, "CREATE_NO_WINDOW", 0) | getattr(subprocess, "BELOW_NORMAL_PRIORITY_CLASS", 0)
    task = subprocess.run(args, env=options, creationflags=flags, check=True, capture_output=True)
    log = task.stdout + task.stderr
    if b"failures 0" not in log or b"ERROR:" in log or b"FAIL " in log:
        raise RuntimeError(log.decode("utf-8", errors="replace")[:900])
    data = case / "work/ingame/local/tempo/matches.jsonl"
    shutil.copyfile(data, base / (variant + ".jsonl"))
    summary = compare_pace(data)
    summary["rules"] = hashlib.sha256(code.read_bytes()).hexdigest()
    print(variant, [(r["soloRate"], r["ownedSeconds"]) for r in summary["results"]], flush=True)
    return variant, summary


if __name__ == "__main__":
    args = argparse.ArgumentParser()
    args.add_argument("run")
    args.add_argument("--workers", type=int, choices=(1, 2, 3), default=3)
    opt = args.parse_args()
    if not opt.run.replace("_", "").replace("-", "").isalnum():
        args.error("Choose a new experiment name")
    place = (LOCAL / opt.run).resolve()
    place.mkdir(parents=True, exist_ok=False)
    with concurrent.futures.ThreadPoolExecutor(max_workers=opt.workers) as pool:
        data = dict(pool.map(lambda key: simulate(place, key), SETTINGS))
    (place / "report.json").write_text(json.dumps(data, indent=2) + "\n", encoding="utf8")
