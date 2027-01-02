"""Calibrate a short-horizon value from paired, continuous participation logs.

This only scores unfinished advances in the training arena. The game has no
access to the replay, the observation horizon or the identity of either map.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path

for setting in ("OPENBLAS_NUM_THREADS", "OMP_NUM_THREADS", "MKL_NUM_THREADS"):
    os.environ[setting] = "1"
import numpy as np

HORIZON = 450
FIELDS = ("bias", "range", "cohesion", "route", "mounted", "room", "walking",
          "boarding", "personnel", "gun", "age", "settled")


def rows(start, end):
    assert (start["map"], start["seed"]) == (end["map"], end["seed"])
    if start["time"] != 4500 or end["time"] < 4500 + HORIZON or start["deathmatch"] >= 0:
        return []
    final = {r["id"]: r for r in end["states"]}
    samples = []
    for r in start["states"]:
        if r["status"] != "quiet" or r["state"] in ("exit", "retreat", "service", "staged"):
            continue
        nxt = final[r["id"]]
        assert all(r[k] == nxt[k] for k in ("g", "born", "sku", "team"))
        assert nxt["first"] < 0 or nxt["first"] > start["time"]
        # Only observations available to the unit at the checkpoint.
        # Do not include hidden proximity or the duration of its later life.
        mode = r["state"]
        x = [1., min(1., max(0, r["end_range"]) / 900),
             min(1., r["end_team"] / 350), min(1., max(0, r["last_goal"]) / 600),
             mode in ("car_move", "car_stop", "carrier_move", "carrier_stop"),
             mode in ("house", "to_house"), mode in ("march", "advance"),
             mode == "pickup", min(1., r["survive"] / 6), r["sku"] == 6,
             min(1., (start["time"] - r["last_order"]) / 600), mode in ("hold", "arrived")]
        y = int(0 <= nxt["first"] <= start["time"] + HORIZON)
        samples.append([*map(float, x), y])
    return samples


def calibrate(records):
    # Give each engagement comparable mass. Duplicated snapshots from
    # identical policy trajectories have already been removed.
    data = np.vstack([a for a, _ in records])
    weights = np.concatenate([np.full(len(a), 1 / len(a)) for a, _ in records])
    weights /= weights.mean()
    x, y = data[:, :-1], data[:, -1]
    reg = np.diag([.01] + [4.] * (x.shape[1] - 1))
    w = np.zeros(x.shape[1])
    for _ in range(32):
        p = 1 / (1 + np.exp(-np.clip(x @ w, -25, 25)))
        grad = x.T @ (weights * (p - y)) + reg @ w
        h = (x.T * (weights * p * (1 - p))) @ x + reg
        delta = np.linalg.solve(h, grad)
        w -= delta
        if np.linalg.norm(delta) < 1e-8:
            break
    assert np.all(np.isfinite(w))
    return w, float(np.average(y, weights=weights))


def fit(files):
    seen, train, valid = set(), [], []
    for path in files:
        snapshots = {}
        for line in path.read_text(encoding="utf-8-sig").splitlines():
            if not line.startswith(("T4500 ", "DATA ")):
                continue
            game = json.loads(line.split(" ", 1)[1])
            key = game["map"], game["seed"]
            if line.startswith("T4500 "):
                snapshots[key] = game
                continue
            if key not in snapshots:
                continue
            samples = rows(snapshots.pop(key), game)
            digest = hashlib.sha256(json.dumps([key, samples]).encode()).hexdigest()
            if not samples or digest in seen:
                continue
            seen.add(digest)
            # Freeze a whole seed, including repeated trajectories on each map.
            (valid if key[1] == 270101 else train).append((np.array(samples), key))
    assert train and valid and not ({key for _, key in valid} & {key for _, key in train})
    w, prior = calibrate(train)
    test = np.vstack([a for a, _ in valid])
    y = test[:, -1]
    pred = 1 / (1 + np.exp(-test[:, :-1] @ w))
    mse = float(np.mean((y - pred) ** 2))
    ref = float(np.mean((y - prior) ** 2))
    return dict(fields=FIELDS, weights=w.round(7).tolist(), horizon=HORIZON, enabled=mse < ref,
                train_games=len(train), test_games=len(valid), train_rows=sum(len(a) for a, _ in train),
                test_rows=len(test), mean=prior, brier=mse, constant_brier=ref,
                input_hash=hashlib.sha256("".join(sorted(seen)).encode()).hexdigest())


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("out", type=Path)
    ap.add_argument("logs", type=Path, nargs="+")
    args = ap.parse_args()
    result = fit(sorted(args.logs))
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(result, indent=2, allow_nan=False) + "\n", encoding="utf8")
    print(json.dumps(result, allow_nan=False))
