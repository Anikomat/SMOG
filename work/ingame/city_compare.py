"""Independent paired holdout with the same packs and economy as gameplay."""
import argparse
import hashlib
import json
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
from statistics import mean

from episodes import GAME, LOCAL, NETWORK, worker


PRESETS = ("moscow", "four_lakes", "plains", "crossing", "basin", "west", "lake", "freight")


def rules_digest(crlf_scripts=None, *, archive=None):
    """Hash exact inputs. Restore recorded script line endings only for archived runs."""
    rules = hashlib.sha256()
    if archive is None:
        paths = [*GAME.glob("sim/*.gd"), *GAME.glob("assets/**/*.json"),
                 GAME / "tests/formation_arena.gd", GAME / "tests/arenas.gd"]
        names = [p.relative_to(GAME).as_posix() for p in paths]
    else:
        names = list(archive)
    for name in sorted(names, key=lambda n: Path(n).parts):
        rules.update(name.encode("utf8"))
        data = (GAME / name).read_bytes() if archive is None else archive[name]
        if crlf_scripts is not None and name.endswith(".gd"):
            data = data.replace(b"\r\n", b"\n")
            endings = crlf_scripts.get(name)
            if endings == "all":
                data = data.replace(b"\n", b"\r\n")
            elif endings:
                lines = data.split(b"\n")
                for line in endings:
                    lines[line-1] += b"\r"
                data = b"\n".join(lines)
        rules.update(data)
    return rules.hexdigest()


def passes(pairs, total, presets=False):
    if len(pairs) != 8 or total["short"] != [0, 0]:
        raise ValueError("Expected eight complete mirrored cases")
    basic = (mean(pairs) > 0 and sum(x > 0 for x in pairs) > sum(x < 0 for x in pairs)
             and total["loss"][0] <= total["loss"][1]*1.08 and pairs[0] >= 0)
    if presets:
        return basic and pairs[1] >= 0 and total["tk"][0] <= total["tk"][1] + 1
    return basic


def compare():
    parser = argparse.ArgumentParser()
    parser.add_argument("run")
    parser.add_argument("--bundle", type=Path)
    parser.add_argument("--kit", type=Path)
    parser.add_argument("--seed", type=int, default=335021)
    parser.add_argument("--workers", type=int, default=3)
    parser.add_argument("--presets", action="store_true", help="longer confirmation on all eight maps at default funds and income")
    parser.add_argument("--summarize", action="store_true", help="read the completed paired logs")
    args = parser.parse_args()
    if not args.run.replace("_", "").isalnum() or not 1 <= args.workers <= 8:
        parser.error("invalid test name or worker count")
    plans, hashes = {}, {}
    for key, path in {
        "bundle": args.bundle, "kit": args.kit,
        "baseline": GAME / "assets/validated_ai.json",
        "basekit": GAME / "assets/formation_policy.json",
    }.items():
        if path:
            hashes[key] = hashlib.sha256(path.read_bytes()).hexdigest()
            if key in {"bundle", "kit"}:
                plans["trial_" + key] = path.resolve().as_posix()
    if not plans:
        parser.error("supply a bundle, a kit, or both")

    # Fixed before viewing outcomes. Hold out the 10 km map through first
    # contact. A separate full battle checks late escalation and endgame.
    cases = [
        ("moscow", 3200, 2160, 1.0),
        ("freight", 1650, 1800, 1.0),
        ("west", 1550, 1440, 1.3),
        ("basin", 1650, 2160, .75),
        ("lake", 1650, 1560, 1.0),
        ("arena", 900, 900, 1.5),
        ("arena", 900, 1200, .7),
        ("arena", 900, 660, 1.0),
    ]
    if args.presets:
        # Confirm a frozen candidate on the stock maps, on fresh seeds, at
        # default economy. Keep the two slow approaches running to 18 min.
        cases = [(name, 5400 if name in ("moscow", "four_lakes") else 3000, 2160, 1.0)
                 for name in PRESETS]
    dest = LOCAL.resolve() / args.run
    dest.mkdir(parents=True, exist_ok=True)
    # An old log must never be attributed to new game code or weights.
    hashes["rules_and_maps"] = rules_digest()
    manifest = dest / "run.json"
    used = dict(seed=args.seed, hashes=hashes)
    if args.presets:
        used["presets"] = True
    if args.summarize:
        if not manifest.is_file() or json.loads(manifest.read_text(encoding="utf8")) != used:
            raise ValueError(f"Cannot verify the recorded models and rules for {args.run}")
    else:
        manifest.write_text(json.dumps({**used, "pending": True}, indent=2), encoding="utf8")

    def collect(index, pair):
        if not args.summarize:
            return worker(GAME, dest, index, pair)
        folder = dest / f"worker{index:02d}"
        if json.loads((folder/"jobs.json").read_text()) != pair:
            raise ValueError(f"job does not match {folder}")
        return [json.loads(x) for x in (folder/"result.jsonl").read_text().splitlines()]

    matches = []
    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        tasks = {}
        for index, (arena, horizon, cash, rate) in enumerate(cases):
            pair = [dict(seed=args.seed+index, side=side, modes=[NETWORK, NETWORK],
                         map=arena, horizon=horizon, rate=rate, cash=cash,
                         deck=[[], []], **plans) for side in range(2)]
            tasks[pool.submit(collect, index, pair)] = index
        for f in as_completed(tasks):
            rows = f.result()
            if [r["side"] for r in rows] != [0, 1] or not all(
                r["seed"] == args.seed+tasks[f] and r["map"] == cases[tasks[f]][0]
                and sum(r["short"]) == 0 and len(r["kits"]) == 2
                and len(r["samples"]) == sum(map(len, r["kits"])) for r in rows
            ):
                raise ValueError(f"Unpaired or incomplete results for case {tasks[f]}")
            for r in rows:
                r["side"] = int(r["side"])
            matches.extend(rows)
            print(rows[0]["map"], [r["scores"] for r in rows], flush=True)
    matches.sort(key=lambda r: (r["seed"], r["side"]))
    assert len(matches) == 2*len(cases)
    def averages(rows):
        return {k: [mean(r[k][r["side"] ^ s] for r in rows) for s in [0, 1]]
                for k in ("scores", "loss", "power", "points", "guns", "tk", "short")}
    pairs = [mean((r["scores"][r["side"]] - r["scores"][1-r["side"]])
                  for r in matches[i:i+2]) for i in range(0, len(matches), 2)]
    total = averages(matches)
    # Screen each model once. Don't choose a later epoch using these games.
    passed = passes(pairs, total, args.presets)
    report = dict(seed=args.seed, hashes=hashes, games=len(matches), mean=total,
                  moscow=averages(matches[:2]), pairs=pairs, passed=passed)
    if args.presets:
        report["maps"] = [case[0] for case in cases]
    (dest/"matches.json").write_text(json.dumps(matches), encoding="utf8")
    (dest/"report.json").write_text(json.dumps(report, indent=2), encoding="utf8")
    if not args.summarize:
        manifest.write_text(json.dumps(used, indent=2), encoding="utf8")
    print("holdout", report["passed"], total, pairs)


if __name__ == "__main__":
    compare()
