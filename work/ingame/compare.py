"""Summarize paired arena/field runs without counting unfinished games as wins."""

import argparse
import json
from collections import Counter, defaultdict
from pathlib import Path

import numpy as np

LOCAL = Path(__file__).resolve().parent / "local"
METRICS = "scores occupation early points power active cash_left paid loss replaced tk tk_people isolated people seats short picked dropped rides walks foot_time air".split()


def pair_counts(values, cut=1e-6):
    return dict(
        ahead=sum(float(v) > cut for v in values),
        level=sum(abs(float(v)) <= cut for v in values),
        behind=sum(float(v) < -cut for v in values),
    )


def result(rows, draws=5000):
    pairs = defaultdict(list)
    for r in rows:
        pairs[int(r["seed"])].append(r)
    for seed, duo in pairs.items():
        if (
            len(duo) != 2
            or sorted(r["side"] for r in duo) != [0, 1]
            or duo[0]["modes"] != duo[1]["modes"][::-1]
        ):
            raise ValueError(f"Expected two sides for {seed}")
        if any(duo[0][k] != duo[1][k] for k in ("cash", "rate", "map")):
            raise ValueError("Different matchup")
    # Resample whole mirrored pairs so the two sides of a seed stay together.
    rng = np.random.default_rng(331129)
    bootstrap = rng.integers(0, len(pairs), size=(draws, len(pairs)))
    metrics = {}
    for key in METRICS:
        v = np.array([[[r[key][r["side"]], r[key][1 - r["side"]]] for r in duo] for duo in pairs.values()])
        a, b = v.mean(axis=(0, 1))
        gap = v[:, :, 0] - v[:, :, 1]
        diff = gap.mean(axis=1)
        ci = np.quantile(diff[bootstrap].mean(axis=1), [0.025, 0.975])
        metrics[key] = dict(
            learner=round(float(a), 4),
            opponent=round(float(b), 4),
            delta=round(float(a - b), 4),
            interval=np.round(ci, 4).tolist(),
            pairs=pair_counts(diff),
        )
        if key == "scores":
            metrics[key]["games"] = pair_counts(gap.flatten())
    done = [1 if r["winner"] == r["side"] else -1 for r in rows if r["winner"] in (0, 1)]
    ties = sum(r["winner"] == 2 for r in rows)
    kits = Counter(int(p) for r in rows for p in r["kits"][r["side"]])
    first = Counter(int(r["kits"][r["side"]][0]) for r in rows if r["kits"][r["side"]])
    shares = {}
    for k in ["learner", "opponent"]:

        def ratio(n, d, side=k):
            return round(float(metrics[n][side] / max(0.00001, metrics[d][side])), 4)

        shares[k] = dict(
            footMarch=ratio("walks", "foot_time"),
            aboard=ratio("rides", "foot_time"),
            shortage=ratio("short", "people"),
            friendly=ratio("tk", "paid"),
        )
    return dict(
        pairs=len(pairs),
        matches=len(rows),
        ticks=sum(r["ticks"] for r in rows),
        completed=len(done) + ties,
        wins=done.count(1),
        defeats=done.count(-1),
        draws=ties,
        noContact=sum(1 for r in rows if r["first"] < 0),
        metrics=metrics,
        kits=dict(sorted(kits.items())),
        openings=dict(sorted(first.items())),
        rates=shares,
    )


def summarize(name):
    base = LOCAL / name
    rows = [json.loads(line) for line in (base / "episodes.jsonl").read_text(encoding="utf8").splitlines()]
    matches = result(rows)
    if any(x["short"][x["side"]] > 0 for x in rows):
        raise ValueError("Understrength transport")
    maps = sorted(set(r["map"] for r in rows))
    match = rows[0]
    inputs = dict(
        name=name,
        source=(base / "snapshot.txt").read_text().strip(),
        maps=maps,
        seeds=sorted(set(r["seed"] for r in rows)),
        candidate=match["modes"][match["side"]],
        opponent=match["modes"][1 - match["side"]],
    )
    report = dict(config=inputs, totals=matches)
    if len(maps) > 1:
        report["by_map"] = {m: result([r for r in rows if r["map"] == m]) for m in maps}
    (base / "report.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf8")
    print(
        name,
        len(rows),
        "matches",
        matches["ticks"],
        "ticks, finished",
        matches["completed"],
        "wins",
        matches["wins"],
        "losses",
        matches["defeats"],
        "no contact",
        matches["noContact"],
    )
    for k in "scores occupation power loss tk tk_people people short picked rides walks foot_time".split():
        row = matches["metrics"][k]
        print(
            f"{k:12} {row['learner']:8.2f} {row['opponent']:8.2f} {row['delta']:+8.2f} {row['interval']}",
            row["pairs"] if k == "scores" else "",
        )
    print("rates", matches["rates"])
    print("opening kits", matches["openings"], "total", matches["kits"])
    for m, res in report.get("by_map", {}).items():
        print(
            m,
            "games",
            res["matches"],
            "score delta",
            res["metrics"]["scores"]["delta"],
            "march",
            res["rates"]["learner"]["footMarch"],
            "vs",
            res["rates"]["opponent"]["footMarch"],
        )


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("runs", nargs="+")
    for name in parser.parse_args().runs:
        summarize(name)
