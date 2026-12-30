"""Fit a regularized contextual advantage model to actual, paired SMOG games.

Each seed schedules 18 starting packages and both spawn sides. Unaffordable
choices are excluded from all decisions and their gradient. Cross-validation
and paired evaluation hold out entire seeds, never random ticks of a match.
"""

import argparse
import hashlib
import json
import re
from collections import Counter
from pathlib import Path

import numpy as np

LOCAL = Path(__file__).resolve().parent / "local"
K = 18


def observations(run):
    root = LOCAL / run
    path = root / "episodes.jsonl"
    gd = (root / "project/sim/formation_policy.gd").read_text(encoding="utf8")
    names = json.loads(re.search(r"const CONTEXT:=(.*)", gd)[1])
    rows = [json.loads(line) for line in path.read_text(encoding="utf8").splitlines()]
    if not rows or any(r["modes"] != [3, 3] or min(map(len, r["kits"])) < 1 for r in rows):
        raise ValueError("Expected randomized purchases by both sides")
    # The first exploration snapshots logged normalized distance and roughness.
    # Restore absolute travel from their public terrain, never from outcomes.
    if len(names) == 16 and names[-1] == "heat":
        assets = root / "project/assets"
        extent = {"arena": 384}
        for card in json.loads((assets / "battlefields.json").read_text(encoding="utf8")):
            file = assets / card["folder"] / "map.json"
            extent[card["id"]] = (
                125 * int(json.loads(file.read_text(encoding="utf8"))["extent"]) / 100
                if card["folder"]
                else 2000
            )
        for row in rows:
            for _t, _side, x, _legal, _action, _last in row["samples"]:
                trip = max(-1.0, min(1.0, (x[4] * extent[row["map"]] - 420.0) / 400.0))
                x.extend([trip, trip * x[3]])
        names.extend(["trip", "rough_trip"])
    counts = Counter(r["seed"] for r in rows)
    if any(n != 18 for n in counts.values()):
        raise ValueError(f"Incomplete mirrored seeds {counts}")
    return (
        rows,
        names,
        dict(
            name=run,
            samples=hashlib.sha256(path.read_bytes()).hexdigest(),
            game=(root / "snapshot.txt").read_text().strip(),
            matches=len(rows),
            ticks=sum(r["ticks"] for r in rows),
            decisions=sum(len(r["samples"]) for r in rows),
            seeds=sorted(counts),
        ),
    )


def objective(r, friendly):
    # Relative return. Score and maintained occupation are the primary
    # objective. Preserve useful field strength and avoid friendly fire.
    # A distant foot march is costly, but short dismounted combat isn't.
    def delta(k):
        return r[k][0] - r[k][1]

    def on_foot(s):
        return r["walks"][s] / max(25, r["foot_time"][s])

    scale = 440.0 / r["ticks"]
    return (
        scale
        * (
            0.48 * delta("scores") / 8
            + 0.24 * delta("occupation") / 31
            + 0.055 * delta("early") / 4
            - 0.055 * friendly * delta("tk") / 15
        )
        + 0.085 * delta("power") / 210
        - 0.08 * delta("loss") / 220
        - 0.05 * (on_foot(0) - on_foot(1)) / 0.18
    )


def design(rows, names, discount, friendly):
    z = np.zeros((len(rows), K, len(names)))
    y = np.array([objective(r, friendly) for r in rows])
    seeds = np.array([int(r["seed"]) for r in rows])
    for i, r in enumerate(rows):
        for t, s, x, legal, a, _prev in r["samples"]:
            if a not in legal or len(x) != len(names):
                raise ValueError("invalid action")
            if len(legal) < 2:
                continue
            weight = (1.0 if s == 0 else -1.0) * (1.0 - (t - 1) / float(r["ticks"])) ** discount
            feature = weight * np.asarray(x)
            # Subtract the exploration expectation over actually legal kits.
            z[i, int(a)] += feature
            z[i, np.asarray(legal, dtype=int)] -= feature / len(legal)
    z = z.reshape(len(rows), -1)
    # Remove side/terrain bias shared by all randomized pairs of one seed.
    for seed in np.unique(seeds):
        ids = seeds == seed
        z[ids] -= z[ids].mean(axis=0)
        y[ids] -= y[ids].mean()
    return z, y, seeds


def fit(z, y, shrink, prior=None):
    # Regularize the correction, not the whole policy. The parent was fit
    # before these games, so no validation targets enter its prediction.
    matrix = z.T @ z + np.eye(z.shape[1]) * shrink
    if prior is None:
        return np.linalg.solve(matrix, z.T @ y)
    return prior + np.linalg.solve(matrix, z.T @ (y - z @ prior))


def train(rows, names, friendly, prior=None):
    large = np.array([r['map'] in ('moscow', 'four_lakes') for r in rows])
    candidates = []
    best, winner = float("inf"), None
    for discount in (1.0, 2.0, 4.0, 7.0, 11.0, 18.0, 28.0):
        z, y, seeds = design(rows, names, discount, friendly)
        folds = np.searchsorted(np.unique(seeds), seeds) % 5
        for shrink in (0.3, 1.0, 3.0, 10.0, 30.0, 100.0, 300.0, 1000.0):
            pred = np.zeros_like(y)
            for k in range(5):
                test = folds == k
                pred[test] = z[test] @ fit(z[~test], y[~test], shrink, prior)
            mse = float(np.mean((pred - y) ** 2))
            stats = dict(
                discount=discount,
                ridge=shrink,
                mse=round(mse, 6),
                baseline_mse=round(float(np.mean(y * y)), 6),
                corr=round(float(np.corrcoef(pred, y)[0, 1]), 5),
                sign=round(float(np.mean(pred * y > 0)), 5),
            )
            if np.any(large):
                stats['large_mse'] = round(float(np.mean((pred[large] - y[large]) ** 2)), 6)
                if prior is not None:
                    stats['parent_large_mse'] = round(float(np.mean((z[large] @ prior - y[large]) ** 2)), 6)
            candidates.append(stats)
            if mse < best:
                best = mse
                winner = (stats, fit(z, y, shrink, prior))
    return winner, candidates


def main():
    p = argparse.ArgumentParser()
    p.add_argument("name")
    p.add_argument("runs", nargs="+")
    p.add_argument("--gains", type=float, nargs="+", default=[1.0, 2.25, 4.0])
    p.add_argument("--friendly", type=float, default=1.0, help="multiplier for measured friendly fire cost")
    p.add_argument("--parent", type=Path, help="fit a residual against an older formation-2 policy")
    args = p.parse_args()
    if not 0.0 <= args.friendly <= 20.0 or not args.name.replace("-", "").replace("_", "").isalnum():
        p.error("bad penalty or run name")
    out = LOCAL / args.name
    out.mkdir(exist_ok=True, parents=True)
    rows, info, names = [], [], None
    for run in args.runs:
        games, current, data = observations(run)
        if names and names != current:
            raise ValueError("Feature schema changed")
        names = current
        rows.extend(games)
        info.append(data)
    if len(set(r["seed"] for r in rows)) < 10:
        raise ValueError("Too few distinct training seeds")
    prior, parent = None, None
    if args.parent:
        raw = args.parent.read_bytes()
        source = json.loads(raw)
        if source.get("schema") != "formation-2" or source.get("features") != names:
            p.error("incompatible parent features")
        gain = float(source["training"]["gain"])
        source_weights = np.asarray(source["weights"], dtype=float)
        if (source_weights.shape != (K * len(names),) or not np.all(np.isfinite(source_weights))
                or np.max(np.abs(source_weights)) > 12 or not np.isfinite(gain) or gain <= 0):
            p.error("invalid parent weights")
        prior = source_weights / gain
        parent = dict(label=source["label"], sha256=hashlib.sha256(raw).hexdigest(), gain=gain)
    (best, weights), candidates = train(rows, names, args.friendly, prior)
    print(f"fitted {len(rows)} matches, {sum(len(r['samples']) for r in rows)} decisions, {best}")
    results = dict(
        schema="formation-fit-1",
        inputs=info,
        folds=5,
        friendly=args.friendly,
        best=best,
        candidates=candidates,
    )
    if parent:
        results["parent"] = parent
    (out / "fit.json").write_text(json.dumps(results, indent=2) + "\n", encoding="utf8")
    for gain in args.gains:
        values = np.round(weights * gain, 7)
        if np.max(np.abs(values)) > 12 or not np.all(np.isfinite(values)):
            raise ValueError("Bad weights")
        model = dict(
            schema="formation-2",
            label=f"{args.name}-x{gain:g}",
            features=names,
            training=dict(
                matches=len(rows),
                decisions=sum(len(r["samples"]) for r in rows),
                discount=best["discount"],
                ridge=best["ridge"],
                gain=gain,
            ),
            weights=values.tolist(),
        )
        if parent:
            model["training"]["parent"] = parent
        if args.friendly != 1.0:
            model["training"]["friendly"] = args.friendly
        dest = out / f"kit-{gain:g}.json"
        dest.write_text(json.dumps(model, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf8")
        example = values.reshape(K, -1) @ [
            1.0,
            1.0,
            0.0,
            0.25,
            0.48,
            0.0,
            0.0,
            0.0,
            0.0,
            0.0,
            0.0,
            0.0,
            0.0,
            0.35,
            0.5,
            0.0,
            0.15,
            0.0375,
        ]
        print(dest.name, np.round(example, 2))


if __name__ == "__main__":
    main()
