"""Fit the three local decisions from matched SMOG rollouts, without launching Godot."""
import argparse
from collections import Counter
from itertools import combinations
from pathlib import Path
import gzip
import hashlib
import json
import os

for setting in ("OPENBLAS_NUM_THREADS", "OMP_NUM_THREADS", "MKL_NUM_THREADS"):
    os.environ[setting] = "1"
import numpy as np

WIDTH = {"order": 10, "post": 10, "entry": 6}
KEYS = ("fire", "hit", "room", "alive", "lost", "present", "held", "switches", "quick", "move", "value")


def reward(a):
    # Outcomes per squad, not bursts. A room earns credit only when used
    # to fire. The entrance policy must get the formation out alive and
    # is not rewarded for attracting fire onto the reinforcement strip.
    if a["head"] == "entry":
        return (.38*a["alive"] - .26*a["lost"] + .20*a["move"]
                + .12*a["present"] + .12*a["held"] + .06*a["hit"])
    return (.18*a["fire"] + .24*a["hit"] + .12*a["room"]
            + .23*a["alive"] - .20*a["lost"] + .22*a["present"] + .18*a["held"]
            - .045*min(5, a["switches"]) - .09*min(4, a["quick"]) + .12*a["value"])


def samples(path):
    raw = path.read_bytes()
    return gzip.decompress(raw) if path.suffix == ".gz" else raw


def read(path):
    seen = set()
    for line in samples(path).decode("utf8").splitlines():
        pair = json.loads(line)
        a = pair[0]
        key = (a["map"], a["head"], a["seed"], a["team"])
        if key in seen:
            raise ValueError(f"Duplicate exercise {key}")
        seen.add(key)
        assert len(pair) == (3 if a["head"] == "entry" else 2)
        for i, row in enumerate(pair):
            assert (row["map"], row["head"], row["seed"], row["team"]) == key
            assert row["choice"] == i and row["calls"] > 0
            assert len(row["x"]) == WIDTH[row["head"]]
            assert all(np.isfinite(row[k]) for k in KEYS) and np.isfinite(row["x"]).all()
            if row["head"] != "entry":
                assert row["group"] == a["group"] and row["x"] == a["x"]
        yield pair


def training_rows(groups, head):
    # Bradley-Terry comparisons. A binary decision compares x with the
    # zero vector (review / keep moving). Entrances compare two legal strips.
    counts = Counter(g[0]["map"] for g in groups)
    for group in groups:
        for a, b in combinations(group, 2):
            adv = reward(b) - reward(a)
            if abs(adv) <= 1e-7:
                continue
            x = np.array(b["x"])
            if head == "entry":
                x -= a["x"]
            # Weight a close outcome less. Never treat the three pairs
            # extracted from one entrance choice as three full battles.
            mass = min(1., abs(adv) / .12) / np.sqrt(counts[a["map"]])
            yield x, float(adv > 0), mass / (3 if head == "entry" else 1)


def fit(groups, head):
    data = list(training_rows(groups, head))
    if not data:
        raise ValueError(f"No decisions with measurable consequences in {head}")
    x, y, sample = (np.array(a) for a in zip(*data))
    sample *= len(groups) / sample.sum()
    # Penalized logistic loss, one Newton step per iteration. Neither the
    # validation group nor the full battlefield games influence the fit.
    reg = np.eye(x.shape[1]) * 1.4
    if head != "entry":
        reg[0, 0] = .55
    w = np.zeros(x.shape[1])
    for iteration in range(32):
        p = 1. / (1. + np.exp(-np.clip(x @ w, -25., 25.)))
        gradient = x.T @ (sample*(p-y)) + reg @ w
        hessian = (x.T * (sample*p*(1.-p))) @ x + reg
        update = np.linalg.solve(hessian, gradient)
        w -= update
        if np.linalg.norm(update) < 1e-8:
            break
    assert np.isfinite(w).all() and np.max(np.abs(w)) < 10.
    return np.round(w, 7), {"iterations": iteration + 1, "comparisons": len(data),
                            "nonzero_features": int(np.sum(np.any(x != 0, axis=0)))}


def assess(groups, weights):
    # This comparison measures only the local action, not the contribution
    # of the old command/dispatch network or the end result of a whole game.
    deltas, scores, outcomes, control = [], [], [], []
    decisions = Counter()
    for group in groups:
        a = group[0]
        if a["head"] == "entry":
            choice = int(np.argmax([np.dot(v["x"], weights) for v in group]))
        else:
            choice = int(np.dot(a["x"], weights) >= 0.)
        decisions[choice] += 1
        per_action = [reward(v) for v in group]
        scores.append(per_action)
        deltas.append(per_action[choice] - np.mean(per_action))
        outcomes.append([group[choice][k] for k in KEYS])
        control.append(np.mean([[v[k] for k in KEYS] for v in group], axis=0))
    values = np.array(deltas)
    return {
        "exercises": len(groups), "actions": dict(decisions),
        "sides": dict(Counter(g[0]["team"] for g in groups)),
        "positive": int((values > 1e-7).sum()), "negative": int((values < -1e-7).sum()),
        "neutral": int((np.abs(values) <= 1e-7).sum()),
        "mean_gain": float(values.mean()),
        "mean_utility": float(np.mean(scores) + values.mean()),
        "utility_by_fixed_choice": np.mean(scores, axis=0).tolist(),
        "learned": dict(zip(KEYS, np.mean(outcomes, axis=0).tolist())),
        "uniform": dict(zip(KEYS, np.mean(control, axis=0).tolist())),
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("input", type=Path)
    ap.add_argument("out", type=Path)
    ap.add_argument("--first", type=int, default=7459011)
    ap.add_argument("--contacts", type=Path)
    args = ap.parse_args()
    files = [args.input] + ([args.contacts] if args.contacts else [])
    batches = [row for f in files for row in read(f)]
    assert len({g[0]["seed"] for g in batches}) == len(batches)
    # Split by entire rounds and alternate sides. Candidate selection never
    # sees the separate whole-game seeds used in the participation report.
    def held(group):
        return ((group[0]["seed"] - args.first) // 1009) % 8 in (3, 6)
    model = {"schema": "infantry-1"}
    report = {"sha256": [hashlib.sha256(samples(f)).hexdigest() for f in files],
              "runs": sum(map(len, batches)), "groups": len(batches),
              "maps": dict(Counter(g[0]["map"] for g in batches))}
    for head in WIDTH:
        rows = [g for g in batches if g[0]["head"] == head]
        train = [g for g in rows if not held(g)]
        test = [g for g in rows if held(g)]
        if len(train) < 30 or len(test) < 8:
            raise ValueError(f"Insufficient {head} comparisons for a split")
        w, summary = fit(train, head)
        model[head] = w.tolist()
        summary["train"] = assess(train, w)
        summary["validation"] = assess(test, w)
        report[head] = summary
        v = summary["validation"]
        # Selecting a constant reference on the training split exposes
        # policies that look good only because one action usually wins.
        # Neither this reference nor the held-out results affect the model.
        fixed = int(np.argmax(summary["train"]["utility_by_fixed_choice"]))
        v["fixed_choice_from_training"] = fixed
        v["gain_over_fixed"] = round(v["mean_utility"] - v["utility_by_fixed_choice"][fixed], 10)
        print(f'{head:5} fit {len(train):4} check {len(test):3} vs mean {v["mean_gain"]:+.5f} '
              f'vs fixed {v["gain_over_fixed"]:+.5f} actions {v["actions"]}')
    args.out.mkdir(parents=True, exist_ok=True)
    for name, data in [("infantry_policy.json", model), ("evaluation.json", report)]:
        # Preserve the Windows checkpoint bytes on every training host.
        raw = (json.dumps(data, indent=2, allow_nan=False) + "\n").replace("\n", "\r\n")
        (args.out / name).write_bytes(raw.encode("utf8"))


if __name__ == "__main__":
    main()
