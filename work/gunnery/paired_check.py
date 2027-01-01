"""Paired holdout comparison. One independent sample per seed (both selector sides averaged)."""
from retrain import ROOT, load, save, np, sys, Path, importlib, argparse


def paired(a, b):
    x, y = np.asarray(a), np.asarray(b)
    diff = y-x
    n = len(diff)
    delta = float(diff.mean())
    se = float(diff.std(ddof=1) / np.sqrt(n))
    return dict(n=n, installed=float(x.mean()), selected=float(y.mean()), gain=delta,
                ci95=[delta-1.96*se, delta+1.96*se], wins=int((diff>0).sum()), losses=int((diff<0).sum()))


def check(stage, folder, game):
    p = folder / stage
    if stage == "selector":
        rows = load(p / "audit.json")
        assert len({r[0] for r in rows}) == len(rows)
        a = np.array([r[1] for r in rows])
        b = np.array([r[2] for r in rows])
        keys = ["objective", "dealt", "received", "kills", "losses", "switches"]
    elif stage == "rotor":
        x, y = [np.array(load(p/f"{name}-rows.json")["rows"]) for name in ["current", "selected"]]
        assert (x[:, 0] == y[:, 0]).all()
        a, b = x[:, 1:], y[:, 1:]
        keys = ["objective", "active", "final", "spent", "completed", "decisions", "front"]
    else:
        mobile = stage == "mobile"
        directory = ROOT / ("work/gunnery" if mobile else "work/positions")
        sys.path.insert(0, str(directory))
        spec = importlib.util.spec_from_file_location("policy_fit", directory / "fit.py")
        fit = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(fit)
        rows = [r for f in sorted((p/"test").glob("*.json")) for r in load(f)]
        assert len({r[0] for r in rows}) == len(rows) == load(p/"report.json")["cases"]["test"][2]
        fit.dataset = lambda _: rows
        name = "mobile_fire.json" if mobile else "firing_positions.json"
        x, y = load(game / "assets" / name), load(p / name)
        if mobile:
            data = fit.prepare("test")
            keys = ["objective", "hits", "chance", "travel", "spent"]
            def values(m):
                pred = fit.predict(fit.decode(m), data[0])[0]
                picks = fit.choose(pred, data[2], m["margin"])
                ids = np.arange(len(picks))
                outcome = data[3][ids, picks]
                return np.c_[np.c_[np.zeros(len(ids)), data[1]][ids, picks], outcome[:, [2, 1, 4, 5]]]
        else:
            data = fit.Data("test")
            keys = ["objective", "hits", "chance", "progress", "cover", "exposure", "wounds"]
            def values(m):
                pred = fit.evaluate(fit.decode(m), data.x)[0]
                picks = data.pick(pred, m["margins"])
                outcome = np.where((picks >= 0)[:, None], data.act[picks], data.base)
                return np.c_[np.where(picks >= 0, data.y[picks], 0.), outcome[:, [1, 2, 5, 7, 8, 9]]]
        a, b = values(x), values(y)
    result = {key: paired(a[:, i], b[:, i]) for i, key in enumerate(keys)}
    save(p/"paired.json", result)
    print(stage, result["objective"])


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("stage", choices=["mobile", "positions", "rotor", "selector"])
    cli.add_argument("--project", type=Path, required=True)
    cli.add_argument("--out", type=Path, required=True)
    args = cli.parse_args()
    check(args.stage, args.out.resolve(), args.project.resolve())
