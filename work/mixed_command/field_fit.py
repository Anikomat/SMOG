"""Learn bounded corrections for three real decisions in full SMOG openings.

This script only processes numeric self-play logs. The last complete round
is reserved by seed before fitting. Within training, a cross-fitted value
baseline reduces noise without using the selected action as a feature.
"""
import argparse
from collections import Counter
import gzip
import hashlib
import json
import os
from pathlib import Path

for setting in ("OPENBLAS_NUM_THREADS", "MKL_NUM_THREADS", "OMP_NUM_THREADS"):
    os.environ[setting] = "1"
import numpy as np

WIDTHS = {"gate": 18, "mission": 20, "window": 14}
MAPS = ("freight", "moscow", "west", "crossing", "lake", "basin", "plains", "four_lakes")
STATS = ("first", "early", "fire", "hit", "room", "inside", "alive", "lost",
         "close", "entered", "active", "control", "retask", "drop",
         "depart", "first_away", "lost_waiting")
LIMIT = 2.
# Samples are settled every five ticks, or at the end of the opening.
AGES = {"gate": (850, 2404), "mission": (850, 1904), "window": (215, 454)}


def reward(head, o):
    # A squad counts once. No bonus for entering a room or getting out of
    # a vehicle. A direct indoor hit is valuable, a silent loss expensive.
    indoor = (.23 if head == "window" else .09) * (o["room"] + o["inside"])
    departure = .15 * o["first_away"] - .20 * o["lost_waiting"] if head == "gate" else 0.
    return (departure + .24 * o["first"] + .13 * o["early"] + .14 * o["fire"] + .30 * o["hit"]
            + indoor + .23 * o["alive"] - .30 * o["lost"] + .10 * o["close"]
            + .14 * o["entered"] + .04 * o["active"] + .16 * o["control"]
            - .035 * o["retask"])


def unpack(path):
    blob = path.read_bytes()
    return gzip.decompress(blob) if path.suffix == ".gz" else blob


def read(raw):
    seen = set()
    for line in raw.splitlines():
        match = json.loads(line)
        m, k = match["map"], match["round"]
        if (m, k) in seen or not 1 <= k <= 6 or m not in MAPS:
            raise ValueError(f"Invalid opening {m} round {k}")
        if match["seed"] != 7811151 + 1009 * (k - 1) + 37 * MAPS.index(m):
            raise ValueError("Unexpected training seed")
        if match["time"] != 4500 and not (match["time"] < 4500 and match["winner"] in (0, 1)):
            raise ValueError("Truncated opening")
        if not (0 <= match["room"] <= match["fire"] <= match["squads"]):
            raise ValueError("Inconsistent match totals")
        seen.add((m, k))
        # Audit the deployment log, independent of the training observer.
        # On a deferred order the next group number can go to either side.
        if not isinstance(match.get("purchases"), list) or not isinstance(match.get("unpaid"), int) or match["unpaid"] < 0:
            raise ValueError("Missing formation payment log")
        receipts = set()
        for tick, side, lane, group, cost in match["purchases"]:
            receipt = (tick, side, lane, group)
            if not (0 <= tick <= match["time"] and side in (0, 1) and lane in range(3)
                    and group >= 0 and cost > 0) or receipt in receipts:
                raise ValueError("Invalid formation transaction")
            receipts.add(receipt)
        for a in match["rows"]:
            if a.get("team") not in (0, 1) or not isinstance(a.get("group"), int) or a["group"] < 0:
                raise ValueError("Invalid formation owner")
            if a.get("head") not in WIDTHS:
                raise ValueError("Unknown decision")
            first, last = AGES[a["head"]]
            if not (first <= a["age"] <= last and a["tick"] >= 0):
                raise ValueError("Invalid observation interval")
            n, c, q = len(a["ids"]), a["choice"], a["outcome"]
            x, p, prior = (np.asarray(a[f], dtype=float) for f in ("features", "prob", "prior"))
            if (x.shape != (n, WIDTHS[a["head"]]) or p.shape != (n,) or prior.shape != (n,)
                    or n < 2 or len(set(a["ids"])) != n or not 0 <= c < n
                    or a["tick"] + a["age"] > match["time"] or a["count"] < 1
                    or np.any(p <= 0.) or not np.isclose(p.sum(), 1., atol=1e-5)
                    or not np.isfinite(x).all() or np.max(np.abs(x)) > 1.001
                    or not np.isfinite(prior).all() or max(prior) > prior[0] + 1e-5
                    or any(s not in q or not np.isfinite(q[s]) for s in STATS)):
                raise ValueError(f"Malformed {a['head']} in {m} round {k}")
            if a["head"] == "gate":
                receipt = (a["tick"], a["team"], a["ids"][c], a["group"])
                if receipt not in receipts:
                    raise ValueError("Unpaid, duplicate or misattributed gate")
                receipts.remove(receipt)
            if a["head"] == "mission" and not isinstance(a.get("adopted"), bool):
                raise ValueError("Missing order status")
            if not np.allclose(p, .8 * softmax(prior) + .2 / n, atol=2e-5):
                raise ValueError("Behaviour probabilities do not match the actor")
            if not (0 <= q["inside"] <= q["room"] <= q["fire"] <= 1.00001
                    and q["inside"] <= q["hit"] <= q["fire"]
                    and 0 <= q["early"] <= q["first"] + 1e-6 and 0 <= q["first"] <= q["fire"]
                    and 0 <= q["lost"] <= 1.00001 - q["fire"]
                    and 0 <= q["first_away"] <= q["first"] and q["first_away"] <= q["depart"] <= 1.00001
                    and 0 <= q["lost_waiting"] <= q["lost"]
                    and q["lost_waiting"] + q["depart"] <= 1.00001
                    and all(0 <= q[key] <= 1.00001 for key in ("close", "entered", "drop", "active", "alive"))
                    and abs(q["control"]) <= 1.00001 and 0 <= q["retask"] <= 5):
                raise ValueError("Inconsistent shot ledger")
            if a["head"] == "window" and (n != 2 or -1 not in a["ids"] or a["count"] != 1):
                raise ValueError("A window compares one squad to passing")
        yield match
    missing = {(m, k) for m in MAPS for k in range(1, 7)} - seen
    if missing:
        raise ValueError(f"Missing complete openings {sorted(missing)}")


def softmax(x):
    a = np.exp(x - np.max(x))
    return a / a.sum()


def unpack_decision(match, a):
    p = np.array(a["prob"], dtype=float)
    p /= p.sum()
    x = np.array(a["features"], dtype=float)
    prior = np.array(a["prior"], dtype=float)
    mean = p @ x
    context = np.r_[1., mean, np.max(x, axis=0) - np.min(x, axis=0), 1. - p[0], a["tick"] / 4500.]
    return {"map": match["map"], "round": match["round"], "seed": match["seed"],
            "x": x, "c": a["choice"], "p": p, "prior": prior, "ctx": context, "a": a,
            "y": reward(a["head"], a["outcome"])}


def value(train, target):
    # The critic never sees the selected action, its cohort, future
    # outcome, seed or map. No critic inputs are needed at runtime.
    z = np.array([a["ctx"] for a in train])
    r = np.array([a["y"] for a in train])
    reg = np.eye(z.shape[1]) * 5.
    reg[0, 0] = .05
    coef = np.linalg.solve(z.T @ z + reg, z.T @ r)
    return np.array([a["ctx"] @ coef for a in target])


def score_terms(a, gain):
    # Behaviour includes uniform exploration. The score and Fisher
    # belong to the unperturbed softmax used by assess().
    x, p, c = a["x"], a["p"], a["c"]
    policy = softmax(a["prior"])
    d = x - policy @ x
    return (policy[c] / p[c]) * d[c] * gain, (d.T * policy) @ d


def step(train, head):
    # Score-function policy gradient with the full categorical Fisher
    # matrix. A single regularized natural-gradient step around the prior
    # keeps the correction modest even if most choices on a map agree.
    by_map = Counter(a["map"] for a in train)
    base = np.zeros(len(train))
    for fold in range(1, 6):
        indices = [i for i, a in enumerate(train) if a["round"] == fold]
        others = [a for a in train if a["round"] != fold]
        base[indices] = value(others, [train[i] for i in indices])
    advantage = np.asarray([a["y"] for a in train]) - base
    sigma = max(.10, float(np.std(advantage)))
    advantage = np.clip(advantage / sigma, -3., 3.)
    mass = np.asarray([1. / np.sqrt(by_map[a["map"]]) for a in train])
    mass /= mass.mean()
    grad = np.zeros(WIDTHS[head])
    fisher = np.zeros((len(grad), len(grad)))
    for a, w, gain in zip(train, mass, advantage):
        change, curvature = score_terms(a, gain)
        grad += w * change
        fisher += w * curvature
    direction = np.linalg.solve(fisher + np.eye(len(grad)) * 4., grad)
    var = float(direction @ fisher @ direction) / len(train)
    # Trust region on the average change of the relative logits. The
    # engine additionally bounds the correction for every single state.
    scale = min(3., .45 / max(1e-8, np.sqrt(var)), 8. / max(1e-8, np.max(np.abs(direction))))
    weights = (direction * scale).round(7)
    if not np.isfinite(weights).all():
        raise ValueError("Invalid natural gradient")
    return weights, {"critic_rmse": float(np.sqrt(np.mean((np.array([a["y"] for a in train]) - base)**2))),
                     "scale": scale, "rms_change": float(scale * np.sqrt(max(0., var))),
                     "identifiable": int(np.count_nonzero(np.diag(fisher) > 1.e-6)),
                     "arm0": sum(a["c"] == 0 for a in train)}


def assess(data, weights, critic):
    # Held-out, importance-weighted *local* estimate. This cannot replace
    # evaluating actual deterministic play on the sealed game panels.
    deltas, ratios = [], []
    games = {}
    switches = 0
    windows = 0
    for a, b in zip(data, critic):
        x, prior, p, c = (a[k] for k in ("x", "prior", "p", "c"))
        proposal = prior + np.clip((x - x[0]) @ weights, -LIMIT, LIMIT)
        policy = softmax(proposal)
        old = softmax(prior)
        j = int(np.argmax(proposal))
        switches += j != 0
        if a["a"]["head"] == "window":
            windows += a["a"]["ids"][j] >= 0
        ratios.append(policy[c] / p[c])
        change = (policy[c] - old[c]) / p[c] * (a["y"] - b)
        deltas.append(change)
        games.setdefault(a["seed"], []).append(change)
    return {"n": len(data), "different": switches, "windows": windows,
            "estimate": float(np.mean(deltas)), "by_match": {k: float(np.mean(v)) for k, v in games.items()},
            "effective": float(np.sum(ratios)**2 / np.sum(np.square(ratios))),
            "sampled": {k: float(np.mean([a["a"]["outcome"][k] for a in data])) for k in STATS}}


def window_results(matches):
    # Descriptive observations only. Skipping this particular window does
    # not prevent a later room claim through the normal simulation.
    counts = {}
    for match in matches:
        for a in match["rows"]:
            if a["head"] != "window":
                continue
            kind = "ready" if any(x[1] for x in a["features"]) else "watch"
            option = "post" if a["ids"][a["choice"]] >= 0 else "pass"
            group = counts.setdefault(kind, {}).setdefault(option, Counter())
            group["n"] += 1
            for stat in ("first", "fire", "hit", "room", "inside", "lost"):
                group[stat] += int(a["outcome"][stat])
    return counts


def fit(raw):
    matches = list(read(raw))
    model = {"schema": "infantry-field-1"}
    report = {"sha256": hashlib.sha256(raw).hexdigest(), "games": len(matches),
              "squads": sum(m["squads"] for m in matches),
              "fired": sum(m["fire"] for m in matches), "rooms": sum(m["room"] for m in matches)}
    report["window_samples"] = window_results(matches)
    report["unpaid"] = sum(m["unpaid"] for m in matches)
    report["purchases"] = sum(len(m["purchases"]) for m in matches)
    report["adopted"] = sum(a["adopted"] for m in matches for a in m["rows"] if a["head"] == "mission")
    for head in WIDTHS:
        data = [unpack_decision(m, a) for m in matches for a in m["rows"] if a["head"] == head]
        train = [a for a in data if a["round"] < 6]
        valid = [a for a in data if a["round"] == 6]
        if len(train) < 30 or len(valid) < 5:
            raise ValueError(f"Too few observations for {head} ({len(train)}, {len(valid)})")
        weights, info = step(train, head)
        model[head] = weights.tolist()
        info.update(train=len(train), maps=dict(Counter(a["map"] for a in train)))
        metrics = info["validation"] = assess(valid, weights, value(train, valid))
        report[head] = info
        print(f"{head:8} train {len(train)} validation {len(valid)} changed {metrics['different']} "
              f"local delta {metrics['estimate']:+.5f} rms {info['rms_change']:.4f}")
    return model, report


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("out", type=Path)
    ap.add_argument("logs", type=Path, nargs="+")
    args = ap.parse_args()
    raw = b"".join(unpack(p).replace(b"\r\n", b"\n").rstrip() + b"\n" for p in args.logs)
    model, report = fit(raw)
    args.out.mkdir(parents=True, exist_ok=True)
    for name, item in [("infantry_field.json", model), ("field_evaluation.json", report)]:
        (args.out / name).write_bytes((json.dumps(item, indent=2, allow_nan=False) + "\n").encode())
    (args.out / "field.jsonl.gz").write_bytes(gzip.compress(raw, compresslevel=9, mtime=0))


if __name__ == "__main__":
    main()
