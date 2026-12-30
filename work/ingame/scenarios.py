"""Reproduce order, contact and flight benchmarks from one isolated ruleset."""

import argparse
import concurrent.futures
import hashlib
import json
import os
import shutil
import subprocess

from episodes import ENGINE, GAME, LOCAL, snapshot


def play(base, project, job):
    category, test, args, marker, count, complete = job
    here = base / category
    here.mkdir(parents=True, exist_ok=True)
    log = here / (args[0] + ".log")
    options = os.environ.copy()
    for key in ("APPDATA", "LOCALAPPDATA"):
        folder = here / args[0] / key
        folder.mkdir(parents=True, exist_ok=True)
        options[key] = str(folder)
    cmd = [
        str(ENGINE),
        "--headless",
        "--path",
        str(project),
        "--log-file",
        str(log),
        "--script",
        f"res://tests/{test}.gd",
        "--",
        *args,
    ]
    flags = getattr(subprocess, "CREATE_NO_WINDOW", 0) | getattr(subprocess, "BELOW_NORMAL_PRIORITY_CLASS", 0)
    p = subprocess.run(cmd, env=options, creationflags=flags, capture_output=True, timeout=1200)
    data = log.read_text(encoding="utf8")
    rows = [line for line in data.splitlines() if line.startswith(marker)]
    if p.returncode or len(rows) != count or "ERROR:" in data or complete not in data:
        raise RuntimeError(f"{log}: {data[-800:]}")
    print(category, args[0], len(rows), flush=True)
    return [category, args[0], count, hashlib.sha256(("\n".join(rows) + "\n").encode()).hexdigest()]


def run():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("run")
    parser.add_argument("--workers", type=int, choices=range(1, 7), default=2)
    args = parser.parse_args()
    if not args.run.replace("_", "").replace("-", "").isalnum():
        parser.error("Invalid result folder")
    base = (LOCAL / args.run).resolve()
    base.mkdir(parents=True, exist_ok=False)
    project = snapshot(base)
    checks = {}
    for name in ("order_field", "air_study", "order_contact"):
        source = GAME / "tests" / (name + ".gd")
        shutil.copyfile(source, project / "tests" / source.name)
        checks[name] = hashlib.sha256(source.read_bytes()).hexdigest()
    maps = json.loads((project / "assets/battlefields.json").read_text(encoding="utf8"))
    jobs = [("air", "air_study", ["12"], "RUN ", 72, "AIR STUDY 72")]
    jobs += [
        ("orders", "order_field", [m["id"], "--extra"], "ORDER ", 6, "FIELD ORDERS PROBE done") for m in maps
    ]
    jobs += [
        ("finish", "order_field", [m["id"], "--extra", "--extended"], "ORDER ", 6, "FIELD ORDERS PROBE done")
        for m in maps
    ]
    jobs += [
        ("contact", "order_contact", [str(i), "--unseen", "--long"], "RUN ", 72, "ORDER CONTACT complete")
        for i in (1, 2, 3)
    ]
    with concurrent.futures.ThreadPoolExecutor(args.workers) as pool:
        products = list(pool.map(lambda job: play(base, project, job), jobs))
    report = dict(rules=(base / "snapshot.txt").read_text().strip(), tests=checks, records=products)
    (base / "manifest.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf8")


if __name__ == "__main__":
    run()
