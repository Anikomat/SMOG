"""Train production low-level policies in a frozen Godot project.

Only --fit runs a full search. Candidates and all raw results go to --out.
The simulator and its installed checkpoints remain read-only.
"""
from pathlib import Path
import argparse
from concurrent.futures import ThreadPoolExecutor
import copy
import importlib.util
import json
import os
import subprocess
import sys
import time

os.environ["OPENBLAS_NUM_THREADS"] = os.environ["OMP_NUM_THREADS"] = "1"
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
ENGINE = ROOT / "work/engine/Godot_v4.5.1-stable_win64_console.exe"
SPLITS = {
    "mobile": [(33170000, 32760), (35350000, 4200), (37490000, 8400)],
    # site_drill reserves seeds >= 24870000 for its two held-out terrains.
    "positions": [(23130000, 39600), (24300000, 6600), (38410000, 9900)],
}
MODELS = dict(mobile="mobile_fire", positions="firing_positions", rotor="rotation_net",
              selector="fire_selection", pace="ground_pace")


def save(path, obj):
    path.write_text(json.dumps(obj, ensure_ascii=False, allow_nan=False, indent=2), encoding="utf-8")


def load(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


class Experiment:
    def __init__(self, args):
        self.project = args.project.resolve()
        self.stage = args.stage
        self.out = args.out.resolve() / self.stage
        self.out.mkdir(parents=True, exist_ok=False)
        self.fit = args.fit
        self.refine = args.refine
        self.workers = args.workers
        self.name = MODELS[self.stage] + ".json"
        self.incumbent = self.project / "assets" / self.name

    def engine(self, tag, script, *params, allow_gate=False):
        profile = self.out / "profile" / tag
        profile.mkdir(parents=True, exist_ok=True)
        log = self.out / (tag + ".log")
        source = f"res://tests/{script}.gd"
        if script=="site_drill" and self.refine:
            source = str(ROOT/"godot/tests/site_drill.gd")
        cmd = [str(ENGINE), "--headless", "--path", str(self.project), "--log-file", str(profile / "godot.log"),
               "--quit-after", "2", "-s", source, "--", *map(str, params)]
        t = time.perf_counter()
        p = subprocess.run(cmd, env=dict(os.environ, APPDATA=str(profile)), creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=1800, cwd=ROOT)
        log.write_bytes(p.stdout)
        if (p.returncode and not (allow_gate and p.returncode == 1)) or b"ERROR:" in p.stdout or b"FAIL " in p.stdout:
            raise RuntimeError((str(log), p.returncode, p.stdout[:800]))
        return time.perf_counter() - t

    def search(self):
        pace = self.stage == "pace"
        options = ["--probe" if pace else "--quick"]
        report = self.out / ("motion.json" if pace else "fire-selection-fit.json")
        if self.fit:
            options = ["--report", report.as_posix()] if pace else ["--fit", "--output-dir", self.out.as_posix()]
        duration = self.engine("search", "train_motion" if pace else "fire_selection_fit", *options, allow_gate=self.fit)
        if not self.fit:
            return {"probe_seconds": duration}
        scores = load(report)
        if pace:
            policy = {k: scores[k] for k in ("parameters", "training")}
            delta = scores["objective"][0] - scores["objective"][1]
            passed = scores["eligible"] and delta > 0
        else:
            policy = {"schema": "fire-selection-1", "weights": scores["weights"]}
            delta = scores["selected"]["objective"] - scores["incumbent"]["objective"]
            passed = delta > 0 and scores["selected"]["objective"] > scores["baseline"]["objective"]
        save(self.out / self.name, policy)
        return dict(seconds=duration, gain=delta, passed=passed, details=scores)

    def samples(self, split, start, count):
        mobile = self.stage == "mobile"
        chunk = 1260 if mobile else 660
        if not self.fit:
            count = 420 if mobile else 660
        folder = self.out / split
        folder.mkdir()

        def job(offset):
            first, n = start + offset, min(chunk, count - offset)
            path = folder / f"{first}.json"
            self.engine(f"{split}-{first}", "fire_drill" if mobile else "site_drill", path.as_posix(), first, n)
            result = load(path)
            if not result or any(not first <= row[0] < first + n for row in result):
                raise ValueError(path)
            return result

        with ThreadPoolExecutor(max_workers=self.workers) as pool:
            rows = [r for part in pool.map(job, range(0, count, chunk)) for r in part]
        if len({r[0] for r in rows}) != len(rows):
            raise ValueError("duplicate seeds")
        print(split, start, count, len(rows), flush=True)
        return rows

    def train_network(self):
        mobile = self.stage == "mobile"
        directory = ROOT / ("work/gunnery" if mobile else "work/positions")
        sys.path.insert(0, str(directory))
        spec = importlib.util.spec_from_file_location("policy_fit", directory / "fit.py")
        fit = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(fit)
        # Use the original optimizer and thresholds, with rollouts from this build only.
        fit.HERE = self.out
        samples = {}
        fit.dataset = samples.__getitem__
        splits = SPLITS[self.stage]
        if self.refine and not mobile:
            splits = [(23530000,39600),(24400000,6600),(48500000,9900)]
        cases = {}
        for split, (first, n) in zip(("train", "dev", "test"), splits):
            if self.refine and mobile and split=="test":
                first=47490000
            if split == "test" and self.fit:
                if self.refine and mobile:
                    fit.fit(seed=2027010121,utility_only=True)
                else:
                    (fit.fit if mobile else fit.train)()
            if self.refine and mobile and split!="test":
                prior=self.out.parents[1]/"mobile"
                rows=[r for path in sorted((prior/split).glob("*.json")) for r in load(path)]
                assert [first,n,len(rows)]==load(prior/"report.json")["cases"][split]
                assert len(set(r[0] for r in rows))==len(rows) and all(first<=r[0]<first+n for r in rows)
                samples[split]=rows
            else:
                samples[split] = self.samples(split, first, n)
            cases[split] = [first, n if self.fit else (420 if mobile else 660), len(samples[split])]
            if not self.fit:
                break
        part = "test" if self.fit else "train"
        data = fit.prepare(part) if mobile else fit.Data(part)

        def assess(model):
            if model["features"] != fit.FEATURES:
                raise ValueError("incompatible feature order")
            if mobile:
                pred = fit.predict(fit.decode(model), data[0])[0]
                actions = fit.choose(pred, data[2], model["margin"])
                return fit.stats(data, actions)
            pred = fit.evaluate(fit.decode(model), data.x)[0]
            return data.score(data.pick(pred, model["margins"]))

        incumbent = assess(load(self.incumbent))
        if not self.fit:
            return dict(cases=cases, probe=incumbent)
        candidate = load(self.out / "candidate.json")
        candidate["run"] = "scale-" + self.stage
        selected = assess(candidate)
        save(self.out / self.name, candidate)
        metric = "utility" if mobile else "reward"
        gain = selected[metric] - incumbent[metric]
        if mobile:
            passed = (gain > 0 and selected["travel"] >= .85 and selected["shots"] >= selected["n"] * .97
                      and selected["by_order"]["column"]["travel"] >= .94 and selected["paired_hit_interval"][0] > 0)
        else:
            passed = gain > 0 and selected["progress"] > .935 and selected["orders"]["column"]["progress"] > .945
        return dict(cases=cases, epoch=candidate["epoch"], incumbent=incumbent, selected=selected, gain=gain, passed=passed)

    def rotor(self):
        # Only two final-layer outputs are exercised by today's helicopter-only
        # dispatcher. Preserve the other five outputs and all shared weights.
        base = load(self.incumbent)
        heads = [1, 6]
        rows = np.array(base["layers"][-1]["w"]).reshape(7, 16)
        biases = np.array(base["layers"][-1]["b"])
        original = np.c_[rows, biases][heads]

        def model(params):
            candidate = copy.deepcopy(base)
            weights, offsets = rows.copy(), biases.copy()
            weights[heads] = params[:, :-1]
            offsets[heads] = params[:, -1]
            candidate["layers"][-1] = {"w": weights.ravel().tolist(), "b": offsets.tolist()}
            return candidate

        def assess(job):
            tag, params, seed, count = job
            path = self.out / (tag + ".json")
            result = self.out / (tag + "-rows.json")
            save(path, model(params))
            self.engine(tag, "rotor_course", path.as_posix(), result.as_posix(), seed, count)
            recorded = load(result)
            values = np.array(recorded["rows"])
            assert list(values[:, 0]) == list(range(seed, seed+count))
            assert all(v == 0 for h, v in enumerate(recorded["heads"]) if h not in heads)
            return dict(score=float(values[:, 1].mean()), visits=recorded["heads"], means=values[:, 2:].mean(axis=0).tolist())

        if not self.fit:
            return assess(("smoke", original, 55330000, 6))
        offset = 1000000 if self.refine else 0
        rng = np.random.default_rng(510312 + offset)
        center = original.copy()
        winners = [original]
        history = []
        with ThreadPoolExecutor(max_workers=self.workers) as pool:
            for epoch in range(4):
                batch = center + rng.normal(size=(10, 2, 17)) * ((.75 if self.refine else .16) * .7**epoch)
                batch[0] = center
                results = list(pool.map(assess, [(f"gen{epoch}-{i}", x, offset+51040000+epoch*100, 12) for i, x in enumerate(batch)]))
                ranked = np.argsort([-x["score"] for x in results])
                center = batch[ranked[:3]].mean(axis=0)
                winners.extend([batch[ranked[0]], center])
                history.append(results)
                print("rotor", epoch, results[ranked[0]], flush=True)
            dev = list(pool.map(assess, [(f"dev{i}", x, offset+51050000, 24) for i, x in enumerate(winners)]))
            winner = max((i for i in range(1, len(winners)) if not self.refine or not np.array_equal(winners[i],original)), key=lambda i: dev[i]["score"])
            old, new = list(pool.map(assess, [("current", original, offset+51060000, 64), ("selected", winners[winner], offset+51060000, 64)]))
        save(self.out / self.name, model(winners[winner]))
        gain = new["score"] - old["score"]
        return dict(history=history, dev=dev, winner=winner, incumbent=old, selected=new, gain=gain,
                    passed=dev[winner]["score"] > dev[0]["score"] and gain > 0)


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("stage", choices=MODELS)
    cli.add_argument("--project", type=Path, required=True)
    cli.add_argument("--out", type=Path, required=True)
    cli.add_argument("--workers", type=int, default=3)
    cli.add_argument("--fit", action="store_true")
    cli.add_argument("--refine", action="store_true", help="second pass for rotor, mobile or positions with fresh test seeds")
    run = Experiment(cli.parse_args())
    started = time.monotonic()
    task = run.train_network if run.stage in SPLITS else run.rotor if run.stage == "rotor" else run.search
    report = task()
    report["elapsed"] = time.monotonic() - started
    save(run.out / "report.json", report)
    print(run.stage, json.dumps({k: v for k, v in report.items() if k in ("cases", "gain", "passed", "elapsed", "visits")}))
