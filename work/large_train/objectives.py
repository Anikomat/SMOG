"""Fit the coordinated objective allocator from paired in-engine episodes."""
import argparse
import hashlib
import json
import os
import subprocess
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

os.environ["OPENBLAS_NUM_THREADS"] = "1"
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
ENGINE = ROOT / "work/engine/Godot_v4.5.1-stable_win64_console.exe"
BASE = np.array([3.5, 1.8, 1.1, 1.3, 2.6, .28, 1.18, .65, .45])
LO = np.array([1.2, .35, .1, .2, .7, .13, .92, .35, .10])
HI = np.array([7., 4.5, 3., 3., 6., .55, 1.65, 1.3, 1.25])
KEYS = ("score converted reached controlled survival trade penalty lost peak_badges excess_seconds "
        "lingering_seconds shared_seconds nuclear_seconds barrage_seconds blast_tick_loss switches").split()
CASES = ["empty", "crossfire", "artillery", "warning", "reinforce", "sectors"]


def save(path, obj):
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(obj, allow_nan=False, ensure_ascii=False, indent=1), encoding="utf8")
    tmp.replace(path)


def launch(args, label, name, jobs, candidates):
    directory = args.out / label / name
    directory.mkdir(parents=True, exist_ok=True)
    packet = dict(map=name, jobs=jobs, candidates=candidates)
    src = directory / "jobs.json"
    report = directory / "results.json"
    if src.exists() and json.loads(src.read_text()) != packet:
        raise RuntimeError(f"Changed experiment at {directory}")
    save(src, packet)
    if report.exists():
        return json.loads(report.read_text())
    cmd = [str(args.engine), "--headless", "--path", str(args.project),
           "--log-file", str(directory/"engine.log"), "-s", "res://tests/strategy_arena.gd",
           "--", src.as_posix(), "--sim-serial"]
    result = subprocess.run(cmd, capture_output=True, timeout=2400,
                            creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    buf = result.stdout + result.stderr
    if result.returncode or b"ERROR:" in buf or b"WARNING:" in buf or b"FAIL " in buf:
        raise RuntimeError(f"{label} {name}: {buf[-2200:]}")
    rows = [json.loads(line[9:]) for line in result.stdout.splitlines() if line.startswith(b"STRATEGY ")]
    n = len(candidates)
    assert len(rows) == len(jobs)*n
    paired = []
    for i, job in enumerate(jobs):
        group = rows[i*n:(i+1)*n]
        assert len({r["spawn"] for r in group}) == 1
        for r in group:
            assert (r["map"], r["seed"], r["side"], r["case"]) == (name, job["seed"], job["side"], CASES[job["case"]])
            assert r["alert"] == job["alert"]
            assert r["calls"] > 0 and np.isfinite([r[k] for k in KEYS]).all()
            assert r["nukes"] == int(job["case"] in (3, 5))
            assert r["skills"] == int(job["case"] in (1, 2, 5))+r["nukes"]
        paired.append(group)
    save(report, paired)
    return paired


def play(args, label, first, scenarios, candidates, test=False, both=False):
    groups = {}
    with ThreadPoolExecutor(args.workers) as pool:
        tasks = {}
        # Queue the large maps first, retaining IDs, seeds and merge order.
        for i, mid in sorted(enumerate(args.maps), key=lambda x: (x[1] not in ("moscow", "four_lakes"), -x[0])):
            jobs = []
            for j in range(scenarios):
                case = (first+i+j)%6
                # Both sides receive the same inventory size. Rotate which
                # scenarios get heavy formations across maps and epochs.
                n = (args.sizes[(i*2+j+first//6) % len(args.sizes)]
                     if args.sizes else args.groups)
                # Never correlate the side with the parity of the scenario.
                # A shift by six jobs keeps the case and reverses sides.
                for side in ([0, 1] if both else [((first+i+j)//6+i)%2]):
                    jobs.append(dict(case=case, seed=first+100*i+j, side=side, steps=args.steps,
                                     alert=(i+side+j//2+first//6)%2==0,
                                     groups=n, test=test))
            # Both 10 km maps are much slower than the six small ones.
            # A whole scenario and its controls always share a process.
            size = max(1, (len(jobs)+2)//3) if mid in ("four_lakes", "moscow") and args.workers>=4 else len(jobs)
            groups[mid] = []
            for begin in range(0, len(jobs), size):
                tag = label if size == len(jobs) else f"{label}/part-{begin:02}"
                tasks[pool.submit(launch, args, tag, mid, jobs[begin:begin+size], candidates)] = (mid, begin)
        finished = 0
        for task in as_completed(tasks):
            name, begin = tasks[task]
            groups[name].append((begin, task.result()))
            finished += 1
            print(label, name, finished, "/", len(tasks), flush=True)
    return [row for name in args.maps for _, batch in sorted(groups[name]) for row in batch]


def describe(rows):
    return [{k: float(np.mean([pair[i][k] for pair in rows])) for k in KEYS}
            for i in range(len(rows[0]))]


def rank(rows):
    """Select on gameplay as well as survival. Keep two-sided fights distinct
    from scenarios where even a lone badge can walk onto an empty point."""
    owned = describe(rows)
    fights = [r for r in rows if r[0]["case"] in ("crossfire", "sectors", "reinforce")]
    challenged = describe(fights) if fights else owned
    merit = []
    for all_games, fight in zip(owned, challenged):
        # Regressions against this round's centre on defended objectives
        # cannot be masked by hiding through an undefended attack.
        merit.append(.7*all_games["score"] + .3*fight["score"]
                     - .24*max(0., owned[0]["converted"]-all_games["converted"])
                     - .24*max(0., challenged[0]["controlled"]-fight["controlled"])
                     - .16*max(0., challenged[0]["converted"]-fight["converted"]))
    return owned, challenged, merit


def evaluate(rows):
    index = sorted({r[0]["map"] for r in rows})
    result = dict(matches=sum(map(len, rows)), means=describe(rows),
                  nukes=sum(g["nukes"] for pair in rows for g in pair),
                  shells=sum(g["shells"] for pair in rows for g in pair),
                  max_initial=max(g["units"] for pair in rows for g in pair),
                  cases={tag: describe([r for r in rows if r[0]["case"] == tag])
                         for tag in sorted({r[0]["case"] for r in rows})},
                  by_map={mid: describe([r for r in rows if r[0]["map"] == mid]) for mid in index})
    # Each observation is the paired mean on one map, not one per vehicle.
    rng = np.random.default_rng(732784)
    ids = rng.integers(0, len(index), size=(10000, len(index)))
    result["paired"] = {}
    result["by_warning"] = {}
    result["by_force"] = {}
    for heavy in (False, True):
        matching = [r for r in rows if (r[0]["units"] >= 120) == heavy]
        if matching:
            result["by_force"]["120+" if heavy else "under120"] = dict(pairs=len(matching), means=describe(matching))
    for warning in (False, True):
        for exposed in (False, True):
            matching = [r for r in rows if r[0]["alert"] == warning and bool(r[0]["nukes"]) == exposed]
            if matching:
                name = ("escalated" if warning else "early") + ("_strike" if exposed else "_quiet")
                result["by_warning"][name] = dict(pairs=len(matching), means=describe(matching))
    for key in KEYS:
        d = np.array([sample[-1][key]-sample[0][key] for sample in result["by_map"].values()])
        result["paired"][key] = dict(delta=float(d.mean()), interval=np.quantile(d[ids].mean(axis=1), [.025, .975]).tolist())
    return result


def train(args):
    start = time.monotonic()
    args.out.mkdir(parents=True, exist_ok=True)
    # A matching packet is only reusable in the same game version.
    files = [*args.project.glob("sim/*.gd"), *args.project.glob("assets/*.json"),
             args.project/"native/smog.dll", *(args.project/"tests"/f"{x}.gd" for x in
             ("frontage_score", "strategy_arena", "corps", "arenas"))]
    manifest = {p.relative_to(args.project).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
                for p in sorted(files)}
    cfg = args.out/"project.json"
    if cfg.exists() and json.loads(cfg.read_text()) != manifest:
        raise RuntimeError("The project or its policies changed. Choose a fresh output folder.")
    save(cfg, manifest)
    settings = {k: v for k, v in vars(args).items() if k not in ("out", "project", "engine", "workers", "verify")}
    settings["verification"] = hashlib.sha256(args.verify.read_bytes()).hexdigest() if args.verify else None
    settings["trainer"] = hashlib.sha256(Path(__file__).read_bytes()).hexdigest()
    lock = args.out/"settings.json"
    if lock.exists() and json.loads(lock.read_text()) != settings:
        raise RuntimeError("The schedule or trainer changed. Use a fresh output folder.")
    save(lock, settings)
    rng = np.random.default_rng(args.seed)
    center = BASE.copy()
    sigma = (HI-LO)*.21
    progress = dict(epochs=[], training_matches=0, candidates=[BASE.tolist()])
    if args.verify:
        data = json.loads(args.verify.read_text())
        selected = data["weights"]
        if (data.get("schema") != "objective-1" or len(selected) != len(BASE)
                or not np.all(np.logical_and(LO <= selected, selected <= HI))):
            raise ValueError("Bad objective-1 model")
    else:
        for epoch in range(args.epochs):
            # Paired symmetric samples on identical terrain and force.
            noise = rng.normal(size=(args.population//2, len(BASE)))*sigma
            models = np.clip(center + np.vstack([noise, -noise]), LO, HI)
            models = np.vstack([center, models]).round(6)
            rows = play(args, f"train-{epoch:02}", args.train_start+epoch*1001, args.scenes, models.tolist())
            stats, challenged, merits = rank(rows)
            top = np.argsort(-np.array(merits), kind="stable")[:max(2, len(models)//3)]
            elite = models[top]
            center = .35*center+.65*elite.mean(axis=0)
            sigma = np.maximum((HI-LO)*.042, .6*sigma+.4*elite.std(axis=0))
            progress["training_matches"] += len(models)*len(rows)
            progress["epochs"].append(dict(means=stats, defended=challenged, merit=merits,
                                           best=int(top[0]), weights=center.tolist()))
            if (epoch+1)%2 == 0 or epoch+1 == args.epochs:
                progress["candidates"].append(center.round(6).tolist())
            save(args.out/"progress.json", progress)
            print("round", epoch+1, "games", progress["training_matches"], "best", merits[top[0]], flush=True)
        dev = play(args, "dev", args.dev_start, 6, progress["candidates"], both=True)
        scores, defended, merits = rank(dev)
        chosen = int(np.argmax(merits))
        selected = progress["candidates"][chosen]
        progress.update(dev=scores, defended=defended, merits=merits,
                        dev_matches=len(dev)*len(scores), selected=chosen)
        save(args.out/"progress.json", progress)
    save(args.out/"candidate.json", dict(schema="objective-1", weights=selected))
    variants = [[], BASE.tolist()]
    if selected != variants[-1]:
        variants.append(selected)
    progress["test_weights"] = variants
    tests = play(args, "test", args.test_start, args.tests, variants, True, True)
    progress.update(test=evaluate(tests), seconds=time.monotonic()-start)
    save(args.out/"report.json", progress)
    print("paired results", json.dumps(progress["test"]["means"]), flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=ROOT/"godot")
    parser.add_argument("--engine", type=Path, default=ENGINE)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--workers", type=int, default=4)
    parser.add_argument("--epochs", type=int, default=6)
    parser.add_argument("--population", type=int, default=8)
    parser.add_argument("--groups", type=int, default=6)
    parser.add_argument("--sizes", type=int, nargs="+",
                        help="Rotate these group counts instead of --groups. Use 12 or more for combined arms.")
    parser.add_argument("--scenes", type=int, default=2)
    parser.add_argument("--tests", type=int, default=6)
    parser.add_argument("--train-start", type=int, default=320000)
    parser.add_argument("--dev-start", type=int, default=571801)
    parser.add_argument("--test-start", type=int, default=914032)
    parser.add_argument("--seed", type=int, default=214663)
    parser.add_argument("--steps", type=int, default=240)
    parser.add_argument("--verify", type=Path)
    parser.add_argument("--maps", nargs="+", help="Restrict to one or more authored map IDs")
    args = parser.parse_args()
    args.out = args.out.resolve()
    args.project = args.project.resolve()
    all_maps = [row["id"] for row in json.loads((args.project/"assets/battlefields.json").read_text(encoding="utf8"))]
    args.maps = args.maps or all_maps
    if set(args.maps)-set(all_maps) or len(set(args.maps))!=len(args.maps):
        parser.error("Unknown or duplicate map")
    if (min(args.epochs, args.scenes, args.tests, args.workers, args.groups, *(args.sizes or []))<1 or args.population<4
            or args.population%2 or args.steps<155 or max(args.scenes, args.tests)>99 or args.test_start<800000
            or not (0 <= args.train_start < args.train_start+args.epochs*1001 <= args.dev_start < args.test_start-999)):
        parser.error("Invalid population, duration or non-independent test set")
    train(args)
