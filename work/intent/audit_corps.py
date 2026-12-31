"""Check a corps run and report what was actually simulated (no Godot needed)."""
from collections import Counter, defaultdict
from itertools import product
import json
from pathlib import Path
from statistics import mean
import argparse


def read(path):
    return json.loads(path.read_text(encoding="utf8"))


def check(valid, context):
    if not valid:
        raise ValueError(context)


def audit(folder, tests):
    report = read(folder / "progress.json")
    cfg = report["settings"]
    n = cfg["groups"]
    counts = Counter()
    sectors = defaultdict(set)
    grades = defaultdict(list)
    samples = 0
    matched = 0
    scoring = 0
    losses = 0

    def validate(game, key, mode):
        meta, rows = game["meta"], game["rows"]
        name = meta["map_id"]
        tag = (name, key, mode)
        check(name in cfg["maps"] and (meta["key"], meta["mode"]) == (key, mode), tag)
        check(meta["initial"] == 20*n and len(rows) == 2*n and min(meta["calls"]) > 0, tag)
        for side in (0, 1):
            own = [r for r in rows if r["side"] == side]
            check(sorted(r["ordinal"] for r in own) == list(range(n)), tag)
            check({(r["t"],r["d"]) for r in own} == set(product(range(3), repeat=2)), tag)
        return name

    for epoch in report["epochs"]:
        games = read(folder / f"train{epoch['epoch']}.json")
        used = 0
        k = cfg["repeats"]
        for game in games:
            name = validate(game, epoch["key"], 2)
            meta = game["meta"]
            check(meta["steps"] == cfg["steps"], name)
            sectors[name].update(meta["points"])
            counts[name] += 1
            scoring += int(sum(meta["scores"]) > 0)
            losses += meta["initial"] - meta["living"]
        for i in range(0,len(games),k):
            for group in zip(*(g["rows"] for g in games[i:i+k])):
                if all(r["decisions"] for r in group):
                    used += sum(r["decisions"] for r in group)
                    matched += k
        check(used == epoch["samples"], epoch["epoch"])
        samples += used
        if "dev" in epoch:
            for g in read(folder / f"dev{epoch['epoch']}.json"):
                sectors[g["meta"]["map_id"]].update(g["meta"]["points"])
    check(counts == Counter({m:len(report["epochs"])*cfg["repeats"] for m in cfg["maps"]}), counts)
    check(sum(counts.values()) == report["train_matches"], counts)
    result = dict(matches=dict(counts), samples=samples, used_groups=matched, groups=report["train_groups"],
                  scoring_games=scoring, losses=losses, tests=[])
    for test in tests:
        grades.clear()
        stats = read(test / "report.json")
        games = read(test / "paired.json")
        check(len(games) == stats["test"]["matches"], test)
        check(read(test / "baseline.json") == read(folder / "baseline.json"), "baseline mismatch")
        n = stats["settings"]["groups"]
        pairs = set()
        for first, second in zip(games[::2], games[1::2]):
            a,b = first["meta"],second["meta"]
            key = a["key"]
            name = validate(first,key,0)
            check(validate(second,key,1)==name and key>=2000, (name,key))
            check(all(a[f] == b[f] for f in ("seed","spawned","points","steps")), (name,key))
            check(a["points"][0] not in sectors[name] and (name,key) not in pairs, (name,key))
            pairs.add((name,key))
            for game in (first,second):
                for row in game["rows"]:
                    label = "candidate" if row["side"] == game["meta"]["mode"] else "baseline"
                    grades[label].append(row)
        check(len(pairs) == stats["test"]["pairs"], test)
        compact = {}
        for label,rows in grades.items():
            check(abs(mean(r["score"] for r in rows)-stats["test"][label]["score"]) < 1e-9, label)
            compact[label] = {}
            for field in ("t","d"):
                for i in range(3):
                    subset = [r for r in rows if r[field]==i]
                    compact[label][field+str(i)] = dict(score=mean(r["score"] for r in subset),
                        damage=mean(r["m"][0] for r in subset), alive=mean(r["m"][1] for r in subset),
                        reached=mean(r["m"][3] for r in subset), width=mean(r["m"][8] for r in subset))
        result["tests"].append(dict(folder=str(test), pairs=len(pairs), orders=compact))
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("training",type=Path)
    parser.add_argument("tests",type=Path,nargs="*")
    args = parser.parse_args()
    print(json.dumps(audit(args.training,args.tests),indent=2))
