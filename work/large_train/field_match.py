"""Evaluate purchasing, capture, losses and overlap from the actual opening."""
import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
import hashlib
import json
import os
from pathlib import Path
from statistics import median
import subprocess
import time

ROOT = Path(__file__).resolve().parents[2]
ENGINE = ROOT/"work/engine/Godot_v4.5.1-stable_win64_console.exe"
MODES = ("prior", "current", "blue", "red", "allies")


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def save(path, obj):
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(obj, allow_nan=False, ensure_ascii=False, indent=1), encoding="utf-8")
    tmp.replace(path)


def run(args, job):
    name, mode, seed = job
    d = args.out/f"{name}-{mode}-{seed}"
    d.mkdir(exist_ok=True)
    path = d/"result.json"
    if path.exists():
        return read(path)
    t = time.monotonic()
    pending = d/"pending.json"
    pending.unlink(missing_ok=True)
    cmd = [str(args.engine), "--headless", "--path", str(args.project), "--log-file", str(d/"engine.log"),
           "-s", "res://tests/field_match.gd", "--", name, str(seed), mode, str(args.ticks),
           pending.as_posix(), "--sim-serial"]
    proc = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                          creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0), timeout=args.timeout)
    if proc.returncode or b"ERROR:" in proc.stdout or b"WARNING:" in proc.stdout or not pending.exists():
        raise RuntimeError(f"{job} failed: {proc.stdout[-1000:]!r}")
    row = read(pending)
    assert row["map"] == name and row["mode"] == mode and (seed < 0 or row["seed"] == seed)
    assert row["native"] and row["ticks"] <= args.ticks and (row["ticks"] == args.ticks or row["winner"] >= 0)
    assert min(row["calls"]) > 0 and row["peak"] > 0
    assert all(side["samples"] == row["ticks"]//5 and 0 <= side["penalty"] <= 1 for side in row["risk"])
    assert all(sum(s[3][i] for s in row["strikes"]) == row["lost_to_strikes"][i] for i in range(2))
    assert sum(row["land"]) == sum(row["land_by_team"])
    assert sum(row["replacement"]) == sum(row["replacements_by_team"])
    assert all(0 <= row["paid_flag_seconds"][i] <= row["possible_flag_seconds"][i] for i in range(2))
    assert sum(row["barrages"]) <= sum(row["shells"]) <= 38*sum(row["barrages"])
    for i in range(2):
        captures = [t for t, j, _, side in row["control_events"] if side == i and row["masks"][j] & (1 << i)]
        assert row["first_capture"][i] == (captures[0] if captures else -1)
        assert len(captures) == row["paid_captures"][i] <= row["seized"][i]
    row["wall_seconds"] = round(time.monotonic()-t, 2)
    save(path, row)
    pending.unlink()
    return row


def summary(rows):
    sides = [r for row in rows for r in row["risk"]]
    total = lambda key: sum(sum(row[key]) for row in rows)
    strikes = sum(len(row["strikes"]) for row in rows)
    times = [t/5 for row in rows for t in row["first_capture"] if t >= 0]
    return dict(matches=len(rows), finished=sum(row["winner"] >= 0 for row in rows),
                ticks=sum(row["ticks"] for row in rows), peak_units=max(row["peak"] for row in rows),
                peaks=[max(r["peak_badges"] for r in row["risk"]) for row in rows],
                captures=sum(sum(row["seized"]) for row in rows),
                paid_captures=total("paid_captures"), neutral=total("openings"),
                median_first_capture_sec=median(times) if times else None, sides_seizing=len(times),
                strikes=strikes, strike_losses=total("lost_to_strikes"),
                units_per_strike=total("lost_to_strikes")/max(1,strikes),
                crew_deaths=total("casualties"), ground_loss_value=total("lost_value"), aircraft_lost=total("air_lost"),
                land_paid=total("land_by_team"), top_up=total("replacements_by_team"), air_refills=total("air_refills"),
                scoring_seconds=total("paid_flag_seconds"), score=sum(sum(r["scores"]) for r in rows),
                flags_active=sum(r["scoring_seconds"] for r in sides)//2,
                badge_seconds=sum(r["badge_seconds"] for r in sides),
                exposed_per_group=sum(r["nuclear_seconds"] for r in sides)/max(1,sum(r["deployed_seconds"] for r in sides)),
                barrages=total("barrages"), shells=total("shells"), shell_losses=total("lost_to_shells"),
                overlap=sum(r["excess_seconds"] for r in sides)/max(1, sum(r["badge_seconds"] for r in sides)),
                lingering=sum(r["lingering_seconds"] for r in sides)/max(1, sum(r["badge_seconds"] for r in sides)))


def swaps(rows):
    """Compare assignments on both sides of each map and seed, excluding draws from wins."""
    games = {}
    for r in rows:
        if r["mode"] in ("blue", "red"):
            games.setdefault((r["map"], r["seed"]), {})[r["mode"]] = r
    if not games or any(len(pair) != 2 for pair in games.values()):
        return None

    def describe(entries, coordinated):
        records = [(r, int(r["mode"] == "red") ^ int(not coordinated))
                   for r in entries]
        first = [r["first_capture"][s] / 5 for r, s in records if r["first_capture"][s] >= 0]
        def add(k):
            return sum(r[k][s] for r, s in records)
        def exposure(k):
            return sum(r["risk"][s][k] for r, s in records)
        return dict(wins=sum(r["winner"] == s for r, s in records),
                    points=add("scores"), paid=add("paid_flag_seconds"), neutral=add("openings"),
                    paid_captures=add("paid_captures"), captures=add("seized"),
                    sides_seizing=len(first), median_first_capture_sec=median(first) if first else None,
                    ground_value=add("lost_value"), strike_losses=add("lost_to_strikes"),
                    shell_losses=add("lost_to_shells"), crew_losses=add("casualties"),
                    badge_seconds=exposure("badge_seconds"),
                    excess_seconds=exposure("excess_seconds"), lingering_seconds=exposure("lingering_seconds"),
                    lingering=exposure("lingering_seconds")/max(1, exposure("badge_seconds")))

    def compare(pairs):
        games = [r for pair in pairs for r in pair.values()]
        return dict(games=len(games), undecided=sum(r["winner"] < 0 for r in games),
                    coordinated=describe(games, True), independent=describe(games, False))
    return dict(all=compare(games.values()),
                by_map={m: compare([pair for (name, _), pair in games.items() if name == m])
                        for m in sorted({k[0] for k in games})})


def main(args):
    args.out = args.out.resolve()
    args.project = args.project.resolve()
    args.out.mkdir(parents=True, exist_ok=True)
    maps = {r["id"]:r["folder"] for r in read(args.project/"assets/battlefields.json")}
    names = args.maps or list(maps)
    jobs = [(name, mode, seed) for name in names for mode in args.modes for seed in args.seeds]
    if len(jobs) != len(set(jobs)) or set(names)-set(maps) or min(args.ticks,args.workers) < 1:
        raise ValueError("Bad map ID, duplicate scenario or invalid size")
    files = [*args.project.glob("sim/*.gd"), *args.project.glob("assets/*.json"),
             args.project/"tests/field_match.gd", args.project/"tests/frontage_score.gd",
             args.project/"native/smog.dll"]
    for name in names:
        if maps[name]:
            files.extend((args.project/"assets"/maps[name]).glob("*.json"))
    config = dict(hashes={p.relative_to(args.project).as_posix():hashlib.sha256(p.read_bytes()).hexdigest()
                          for p in sorted(files)}, ticks=args.ticks, jobs=[list(x) for x in jobs])
    stamp = args.out/"settings.json"
    if stamp.exists() and read(stamp) != config:
        raise ValueError("Experiment inputs changed. Use a new folder.")
    save(stamp, config)
    played = {}
    with ThreadPoolExecutor(args.workers) as pool:
        tasks = {pool.submit(run,args,job):job for job in jobs}
        for future in as_completed(tasks):
            row = played[tasks[future]] = future.result()
            print(len(played), "/", len(jobs), tasks[future], "winner", row["winner"],
                  row["scores"], "ticks", row["ticks"], "strikes", len(row["strikes"]), flush=True)
    rows = [played[job] for job in jobs]
    result = dict(modes={mode:summary([r for r in rows if r["mode"] == mode]) for mode in args.modes}, rows=rows)
    paired = swaps(rows)
    if paired:
        result["swaps"] = paired
    save(args.out/"report.json", result)
    print(json.dumps(result["modes"]))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=ROOT/"godot")
    parser.add_argument("--engine", type=Path, default=ENGINE)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--workers", type=int, default=3)
    parser.add_argument("--maps", nargs="+")
    parser.add_argument("--seeds", type=int, nargs="+", default=[-1])
    parser.add_argument("--modes", nargs="+", choices=MODES, default=["current"])
    parser.add_argument("--ticks", type=int, default=12000)
    parser.add_argument("--timeout", type=int, default=7200)
    main(parser.parse_args())
