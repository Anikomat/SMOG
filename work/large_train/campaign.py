"""Paired native retraining of every active joint head on both 10 km maps.

Write only to --out. SMOG_LARGE_PROJECT may pin an isolated Godot project.
An interrupted batch can be replayed with the same arguments plus --resume.
"""
import argparse
import hashlib
import json
import os
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

os.environ["OPENBLAS_NUM_THREADS"] = "1"
os.environ["OMP_NUM_THREADS"] = "1"
import numpy as np

import joint
from worker import D, G, MAPS, play, prepare


def save(path, obj):
    temp = path.with_suffix(path.suffix + ".tmp")
    temp.write_text(json.dumps(obj, ensure_ascii=False, allow_nan=False, indent=1), encoding="utf8")
    temp.replace(path)


def fingerprint():
    files = [*G.glob("sim/*.gd"), *G.glob("assets/*.json"), G/"native/smog.dll",
             G/"tests/frontage_score.gd", *(D/f for f in ("worker.py", "opponent.py", "joint.py", "campaign.py", "arena.gd"))]
    for name in MAPS:
        files.extend((G/"assets"/name).rglob("*.json"))
    return {str(p.relative_to(G) if p.is_relative_to(G) else p.name): hashlib.sha256(p.read_bytes()).hexdigest()
            for p in sorted(files)}


def measure(row):
    side = row["seed"] % 2
    risk = row["risk"][side]
    return {**{k: row[k] for k in ("score", "control", "flags", "own", "enemy", "advance",
                                    "reinforcement", "air", "blast_tick_loss")},
            **{k: risk[k] for k in ("penalty", "excess_seconds", "lingering_seconds", "shared_seconds", "nuclear_seconds", "barrage_seconds")},
            "merit": row["score"] / np.sqrt(row["initial"]/96.),
            "captured": float(row["first"]!=-1),
            "ground_loss_value": row["losses"]["crew_and_equipment"][side],
            "air_loss_value": row["losses"]["aircraft"][side],
            "enemy_impacts": row["impacts"][1], "own_impacts": row["impacts"][0],
            "enemy_shells": row["shells"][1], "own_shells": row["shells"][0],
            "nukes": sum(row["nukes"]), "shells": sum(row["shells"])}


def evaluate(rows):
    """A scenario is the sampling unit. Baseline and candidate share seed, map, variant and side."""
    tests = {}
    for r in rows:
        tests.setdefault((r["map"], r["variant"], r["seed"]), []).append(measure(r))
    sets = list(tests.values())
    if min(map(len, sets)) != max(map(len, sets)):
        raise ValueError("Incomplete comparisons")
    means = [{k: float(np.mean([x[k] for x in model])) for k in model[0]} for model in zip(*sets)]
    changes = []
    for j in range(1, len(means)):
        diff = np.array([pair[j]["merit"] - pair[0]["merit"] for pair in sets])
        draws = np.random.default_rng(53904).choice(diff, (5000, len(diff))).mean(axis=1)
        changes.append({"mean": float(diff.mean()), "wins": int(sum(diff > .00001)),
                        "losses": int(sum(diff < -.00001)), "pairs": len(diff),
                        "interval": np.quantile(draws, [.025, .975]).tolist()})
    return dict(means=means, changes=changes)


def schedule(start, count, ticks):
    # Every group of 12 covers each variant on both maps. Another group
    # reverses the sides. Alternate the first map to balance short batches.
    for i in range(count):
        variant = (0, 4, 1, 2, 3, 5)[i % 6]
        mid = MAPS[(i % 2 + i//6) % 2]
        # Rotate the money bracket for each variant independently of side.
        seed = start + 8*i + 2*((i%6+i//24+i//6%2)%4) + (i + i//12) % 2
        yield (mid, seed, ticks, variant)


def batch(pool, workers, path, tasks):
    if path.is_file():
        rows = json.loads(path.read_text(encoding="utf8"))
        if len(rows) == len(tasks) and all(
                (r["map"], r["seed"], r["variant"]) == (args[0], args[1], args[3])
                for r, (_, args) in zip(rows, tasks)):
            return rows
        raise ValueError(f"Wrong cached batch {path}")
    rows = [None]*len(tasks)
    # Long matches first. A directory is never shared by simultaneous engines.
    queue = iter(sorted(range(len(tasks)), key=lambda j: -tasks[j][1][3]))
    live = {}
    while True:
        for worker in workers:
            if any(w == worker for w, _ in live.values()):
                continue
            i = next(queue, None)
            if i is None:
                break
            v, scenario = tasks[i]
            future = pool.submit(play, worker, joint.unpack(v), *scenario)
            live[future] = (worker, i)
        if not live:
            break
        done = next(as_completed(live))
        _, index = live.pop(done)
        rows[index] = done.result()
    save(path, rows)
    return rows


def run(args):
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=args.resume)
    config = dict(seed=args.seed, rounds=args.rounds, pairs=args.pairs, ticks=args.ticks,
                  dev=args.dev, test=args.test, heads=joint.keys, parameters=len(joint.idx),
                  files=fingerprint())
    if args.resume:
        if config != json.loads((out/"settings.json").read_text(encoding="utf8")):
            raise ValueError("Models or simulation changed. Use the pinned project or start a fresh run.")
    else:
        save(out/"settings.json", config)
        save(out/"baseline.json", joint.base)
    workers = [prepare(i, out/"workers") for i in range(args.workers)]
    rng = np.random.default_rng(args.seed)
    zero = np.zeros(len(joint.idx))
    if joint.unpack(zero) != joint.base:
        raise ValueError("Zero perturbation must exactly reproduce all incumbent parameters")
    current = zero.copy()
    evidence = np.zeros(len(joint.keys), dtype=np.int64)
    calls = np.zeros_like(evidence)
    history = []
    choices = [zero]
    steps = list(schedule(4100000+args.seed*10000, args.rounds*args.pairs, args.ticks))
    start = time.monotonic()
    with ThreadPoolExecutor(args.workers) as pool:
        for epoch in range(args.rounds):
            scale = .75 - .30*epoch/max(1, args.rounds-1)
            directions = rng.standard_normal((args.pairs, len(zero)))
            tasks = [(current + sign*scale*directions[k], steps[epoch*args.pairs+k])
                     for k in range(args.pairs) for sign in [1., -1.]]
            rows = batch(pool, workers, out/f"train-{epoch:02}.json", tasks)
            grad = np.zeros_like(zero)
            active = np.zeros_like(evidence)
            for direction, plus, minus in zip(directions, rows[::2], rows[1::2]):
                counts = np.array([plus["hits"].get(k, 0)+minus["hits"].get(k, 0) for k in joint.keys])
                calls += counts
                advantage = np.clip((measure(plus)["merit"]-measure(minus)["merit"])/20., -1., 1.)
                if abs(advantage) < 1.e-6:
                    continue
                active += counts > 0
                grad += direction*advantage*(counts > 0)[joint.idx]
            evidence += active
            # Freeze inactive heads, including the old commander outside
            # fallback matches. No weight decay on a no-op intervention.
            mask = active[joint.idx]
            update = .32*grad/np.sqrt(np.maximum(1, mask))
            current = np.where(mask, np.clip(.985*current+update, -1.4, 1.4), current)
            history.append(dict(epoch=epoch+1, matches=len(rows), nuclear=sum(sum(r["nukes"]) for r in rows),
                                enemy_impacts=sum(r["impacts"][1] for r in rows),
                                own_impacts=sum(r["impacts"][0] for r in rows),
                                enemy_shells=sum(r["shells"][1] for r in rows),
                                shells=sum(sum(r["shells"]) for r in rows), dense=sum(r["initial"]==400 for r in rows)))
            state = {"history": history, "calls": dict(zip(joint.keys, calls.tolist())),
                     "active_pairs": dict(zip(joint.keys, evidence.tolist()))}
            save(out/"progress.json", state)
            if epoch+1 in {max(1, args.rounds//2), args.rounds}:
                choices.append(current.copy())
                save(out/f"epoch-{epoch+1}.json", joint.unpack(current))
            print("trained", epoch+1, history[-1], "seconds", int(time.monotonic()-start), flush=True)
        if args.pairs*args.rounds >= 12 and not np.all(calls > 0):
            raise RuntimeError(f"Unobserved joint heads: {state['calls']}")
        tasks = [(v, job) for job in schedule(5700000+args.seed*10000, args.dev, args.ticks+40) for v in choices]
        dev = batch(pool, workers, out/"dev.json", tasks)
        state["dev"] = evaluate(dev)
        # Always evaluate a trained challenger. The incumbent is a separate
        # control and the script never publishes a model to the game.
        means = state["dev"]["means"]
        pick = max(range(1, len(choices)), key=lambda i: means[i]["merit"])
        state["selected"] = pick
        save(out/"candidate.json", joint.unpack(choices[pick]))
        save(out/"progress.json", state)
        print("dev", state["dev"]["changes"], "selected", pick, flush=True)
        tasks = [(v, job) for job in schedule(7200000+args.seed*10000, args.test, args.ticks+90)
                 for v in (zero, choices[pick])]
        tests = batch(pool, workers, out/"test.json", tasks)
        state["test"] = evaluate(tests)
        state["by_map"] = {m: evaluate([r for r in tests if r["map"] == m]) for m in MAPS
                           if any(r["map"] == m for r in tests)}
        state["by_variant"] = {k: evaluate([r for r in tests if r["variant"] == k])
                               for k in sorted({r["variant"] for r in tests})}
        state["seconds"] = time.monotonic()-start
        save(out/"report.json", state)
        print("held out", state["test"]["changes"], "seconds", int(state["seconds"]), flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--rounds", type=int, default=12)
    parser.add_argument("--pairs", type=int, default=6)
    parser.add_argument("--ticks", type=int, default=240)
    parser.add_argument("--workers", type=int, default=4)
    parser.add_argument("--seed", type=int, default=83)
    parser.add_argument("--dev", type=int, default=24)
    parser.add_argument("--test", type=int, default=48)
    parser.add_argument("--resume", action="store_true")
    args = parser.parse_args()
    if min(args.rounds,args.pairs,args.workers,args.dev,args.test)<1 or args.ticks<100 or not 0<=args.seed<140:
        parser.error("Invalid run size or seed")
    run(args)
