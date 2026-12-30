"""Run reproducible Godot pairs using isolated copies of the game rules."""

import argparse
import concurrent.futures
import hashlib
import json
import os
import random
import shutil
import subprocess
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LOCAL = Path(__file__).parent / "local"
GAME = ROOT / "godot"
ENGINE = ROOT / "work/engine/Godot_v4.5.1-stable_win64_console.exe"
LEGACY, RULES, NETWORK, EXPLORE = range(4)


def snapshot(dest, extras=None, model=None):
    paths = [GAME / "project.godot", GAME / "tests/formation_arena.gd", GAME / "tests/arenas.gd"]
    paths += sorted((GAME / "sim").glob("*.gd"))
    paths += sorted((GAME / "assets").rglob("*.json"))
    out = dest / "project"
    check = hashlib.sha256()
    files = [(path.relative_to(GAME), path) for path in paths]
    for name, directory in (extras or {}).items():
        # Use the same custom-map entry point as the client. Rendering
        # assets do not participate in navigation or combat.
        for file in ("map.json", "environment.json", "lod/landscape.json"):
            if (directory / file).is_file():
                files.append((Path("custom") / name / file, directory / file))
    if model:
        files.append((Path("trial.json"), model))
    for rel, path in files:
        check.update(rel.as_posix().encode())
        check.update(path.read_bytes())
        dst = out / rel
        if dst.is_file() and dst.read_bytes() != path.read_bytes():
            raise ValueError(f"Snapshot {rel} changed. Use a new run name.")
        dst.parent.mkdir(exist_ok=True, parents=True)
        if not dst.exists():
            shutil.copyfile(path, dst)
    (dest / "snapshot.txt").write_text(check.hexdigest())
    return out


def generate(args):
    learner = {"rules": RULES, "network": NETWORK}[args.candidate]
    rival = {"rules": RULES, "legacy": LEGACY}[args.opponent]
    maps = args.maps.split(",")
    pairs = []
    for k in range(args.seeds):
        seed = args.seed + k
        rng = random.Random(1396193 * seed)
        if args.mirror:
            # Same policy, fixed cash and rate. Each seed is one game.
            pairs.append(
                [
                    dict(
                        seed=seed,
                        side=0,
                        modes=[learner, learner],
                        deck=[[], []],
                        map=maps[k % len(maps)],
                        horizon=args.horizon,
                        rate=1.0,
                        cash=2160,
                        policy="res://trial.json" if args.model else "",
                    )
                ]
            )
            continue
        if args.train:
            # A stratified, randomized first action. Later orders explore
            # independently inside the remaining budget on each side.
            packs = list(range(18))
            rng.shuffle(packs)
            duels = list(zip(packs[::2], packs[1::2], strict=True))
            if maps == ["arena"]:
                cash = [480, 600, 780, 960, 1200, 660, 540, 1140, 360][k % 9]
                rate = [0.6, 1.0, 1.5, 2.0][(k // 3) % 4]
            else:
                cycle = k // len(maps)
                cash = [2160, 1320, 960, 2460][cycle % 4]
                rate = [1.0, 0.7, 1.3, 1.5][(cycle + k % len(maps)) % 4]
        else:
            duels = [(None, None)]
            cash = (
                [480, 660, 900, 1200, 1500, 600, 960, 780][k % 8]
                if maps == ["arena"]
                else [2160, 1320, 2400, 1620, 960][(k // len(maps)) % 5]
            )
            rate = (
                [1.0, 0.7, 1.3, 1.5][(k // len(maps)) % 4]
                if maps != ["arena"]
                else [0.65, 1.0, 1.55][(k // 4) % 3]
            )
        for left, right in duels:
            pair = []
            for side in [0, 1]:
                deck = [[left], [right]] if args.train else [[], []]
                modes = [EXPLORE, EXPLORE] if args.train else [learner, rival]
                if side:
                    deck.reverse()
                    modes.reverse()
                pair.append(
                    dict(
                        seed=seed,
                        side=side,
                        modes=modes,
                        deck=deck,
                        map=maps[k % len(maps)],
                        horizon=args.horizon,
                        rate=rate,
                        cash=cash,
                        policy="res://trial.json" if args.model and not args.train else "",
                    )
                )
            pairs.append(pair)
    return pairs


def worker(project, base, number, jobs):
    d = base / f"worker{number:02d}"
    d.mkdir(exist_ok=True, parents=True)
    settings = os.environ.copy()
    for key in ("LOCALAPPDATA", "APPDATA"):
        p = d / key
        p.mkdir(exist_ok=True)
        settings[key] = str(p)
    plan = d / "jobs.json"
    raw = d / "result.jsonl"
    log = d / "log.txt"
    plan.write_text(json.dumps(jobs), encoding="utf8")
    cmd = [
        str(ENGINE),
        "--headless",
        "--path",
        str(project),
        "--single-threaded-scene",
        "--log-file",
        str(d / "godot.log"),
        "--script",
        "res://tests/formation_arena.gd",
        "--",
        str(plan),
        str(raw),
    ]
    flags = getattr(subprocess, "CREATE_NO_WINDOW", 0) | getattr(subprocess, "BELOW_NORMAL_PRIORITY_CLASS", 0)
    with log.open("w", encoding="utf8") as output:
        run = subprocess.run(
            cmd, env=settings, stdout=output, stderr=subprocess.STDOUT, creationflags=flags, check=False
        )
    report = log.read_text(encoding="utf8", errors="replace")
    if run.returncode or "SCRIPT ERROR" in report or "ERROR:" in report:
        raise RuntimeError(f"{log} exit {run.returncode} {report[:1000]}")
    records = [json.loads(line) for line in raw.read_text(encoding="utf8").splitlines()]
    if len(records) != len(jobs) or any(not row.get("ticks") for row in records):
        raise RuntimeError(f"Incomplete worker {number}")
    return records


def main():
    p = argparse.ArgumentParser()
    p.add_argument("run")
    p.add_argument("--workers", type=int, default=4)
    mode = p.add_mutually_exclusive_group()
    mode.add_argument("--train", action="store_true")
    mode.add_argument(
        "--mirror", action="store_true", help="both sides use the candidate at the default economy"
    )
    p.add_argument("--candidate", choices=["rules", "network"], default="rules")
    p.add_argument("--opponent", choices=["legacy", "rules"], default="legacy")
    p.add_argument("--model", type=Path)
    p.add_argument("--seeds", type=int, default=8)
    p.add_argument("--seed", type=int, default=9100)
    p.add_argument("--maps", default="arena")
    p.add_argument(
        "--map-dir", type=Path, help="test-only directory containing a subfolder per additional map ID"
    )
    p.add_argument("--horizon", type=int, default=420)
    args = p.parse_args()
    if not args.run.replace("-", "").replace("_", "").isalnum() or not 1 <= args.workers <= 12:
        p.error("invalid run name or worker count")
    base = (LOCAL / args.run).resolve()
    catalogue = json.loads((GAME / "assets/battlefields.json").read_text(encoding="utf8"))
    known = {"arena"} | {r["id"] for r in catalogue}
    extra = {}
    for name in args.maps.split(","):
        if name in known:
            continue
        if (
            not name.replace("_", "").isalnum()
            or not args.map_dir
            or not (args.map_dir / name / "map.json").is_file()
        ):
            p.error(f"unknown map {name!r}")
        extra[name] = args.map_dir / name
    if args.seeds < 1 or args.horizon < 1:
        p.error("positive horizon and seeds required")
    project = snapshot(base, extra, args.model if not args.train else None)
    pairs = generate(args)
    args_info = vars(args).copy()
    args_info["map_dir"] = bool(args.map_dir)
    args_info["model"] = "" if args.model is None else hashlib.sha256(args.model.read_bytes()).hexdigest()
    (base / "config.json").write_text(json.dumps(args_info, indent=2) + "\n", encoding="utf8")
    workers = min(args.workers, len(pairs))
    jobs = [[row for pair in pairs[w::workers] for row in pair] for w in range(workers)]
    now = time.monotonic()
    print(f"{args.run} games {sum(map(len, pairs))} workers {workers} horizon {args.horizon}", flush=True)
    results = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as pool:
        futures = [pool.submit(worker, project, base, i, tasks) for i, tasks in enumerate(jobs)]
        for f in concurrent.futures.as_completed(futures):
            results.extend(f.result())
            print(f"{len(results)} done, {round(time.monotonic() - now, 1)}s", flush=True)
    for row in results:
        for k in ("seed", "side", "cash"):
            row[k] = int(row[k])
    results.sort(key=lambda x: (x["seed"], x["side"], x["kits"][x["side"]]))
    (base / "episodes.jsonl").write_text("".join(json.dumps(x) + "\n" for x in results), encoding="utf8")
    print(
        f"{args.run} {len(results)} games, {sum(x['ticks'] for x in results)} ticks in {round(time.monotonic() - now, 2)}s"
    )


if __name__ == "__main__":
    main()
