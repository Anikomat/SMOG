"""Order execution and air mission evidence from isolated headless games."""

import hashlib
import json
import statistics
from collections import Counter
from pathlib import Path

LOCAL = Path(__file__).resolve().parent / "local"
STUDY = LOCAL / "scenariosRelease"


def raw(path, marker):
    text = path.read_text(encoding="utf8")
    if "ERROR:" in text or "FAIL " in text:
        raise ValueError(path)
    return [s for s in text.splitlines() if s.startswith(marker)]


def fingerprint(rows):
    return hashlib.sha256(("\n".join(rows) + "\n").encode()).hexdigest()


def records(directory, marker="RUN "):
    all_rows = []
    for log in sorted(directory.glob("*.log")):
        all_rows.extend(raw(log, marker))
    assert all_rows, directory
    return all_rows


def march(folder):
    lines = records(folder, "ORDER ")
    assert len(lines) == 36
    stats = {}
    unique = set()
    for row in lines:
        _, map_id, mode, *words = row.split()
        d = {k: float(v) for k, v in zip(words[::2], words[1::2], strict=True)}
        unique.add((map_id, mode, d["gate"], d["kit"]))
        assert 0 <= d["arrived"] <= d["near"] <= d["alive"] <= d["slots"] == 20
        for name in ("all", map_id, mode):
            stats.setdefault(name, Counter()).update(
                {
                    k: d[k]
                    for k in ("slots", "alive", "arrived", "near", "stalled", "pickups", "actions", "losses")
                }
            )
    assert len(unique) == len(lines)
    return dict(checksum=fingerprint(lines), trials=len(lines), totals=stats)


def contact(folder, start=128):
    lines = records(folder)
    trials = [json.loads(x[4:]) for x in lines]
    assert len(trials) == 216
    assert {(x["mode"], x["tempo"], x["seed"]) for x in trials} == {
        (m, t, s) for m in (1, 2, 3) for t in range(3) for s in range(start, start + 24)
    }
    stats = {}
    for r in trials:
        for name in ("all", "order" + str(r["mode"]), "tempo" + str(r["tempo"])):
            stats.setdefault(name, Counter()).update(
                {
                    k: r[k]
                    for k in (
                        "reached",
                        "slots",
                        "survivors",
                        "near",
                        "inside",
                        "open",
                        "paused",
                        "cover",
                        "delay",
                        "loss",
                        "retreat",
                        "duty",
                        "moved",
                    )
                }
            )
    for s in stats.values():
        s["pausedRate"] = round(s["paused"] / s["open"], 6)
        s["moveRate"] = round(s["moved"] / s["open"], 6)
    return dict(checksum=fingerprint(lines), trials=len(lines), seeds=[start, start + 23], totals=stats)


def flight(folder):
    lines = records(folder)
    trials = [json.loads(x[4:]) for x in lines]
    assert len(trials) == 72
    assert {(r["type"], r["id"], r["team"]) for r in trials} == {
        (k, i, t) for k in (2, 19, 20) for i in range(12) for t in (0, 1)
    }

    def bounds(k, scale=1.0):
        values = [r[k] * scale for r in trials]
        return [round(v, 3) for v in (min(values), statistics.mean(values), max(values))]

    by_kind = {}
    for name, valid in [("gun", [19]), ("sam", [20]), ("tank", [2]), ("all", [19, 20, 2])]:
        rows = [x for x in trials if x["type"] in valid]
        by_kind[name] = dict(
            trials=len(rows),
            **{
                k: round(sum(x[k] for x in rows), 3)
                for k in (
                    "firstTargets",
                    "shotsOn",
                    "firstRelease",
                    "arrivals",
                    "shot",
                    "kills",
                    "lost",
                    "damage",
                    "tk",
                )
            },
        )
    return dict(
        checksum=fingerprint(lines),
        trials=len(lines),
        totals=by_kind,
        launchSeconds=bounds("delay", 0.2),
        arrivalSeconds=bounds("arriveSpan", 0.2),
        separationMetres=bounds("entryGap", 10.0),
        headingDegrees=bounds("headingGap"),
    )


def scenarios():
    meta = json.loads((STUDY / "manifest.json").read_text(encoding="utf8"))
    assert len(meta["records"]) == 16
    for category, case, count, digest in meta["records"]:
        source = raw(
            STUDY / category / (case + ".log"), "ORDER " if category in ("orders", "finish") else "RUN "
        )
        assert len(source) == count and fingerprint(source) == digest
    return dict(
        manifest=meta,
        orders=dict(
            previous=march(LOCAL / "ordersBase"),
            current=march(STUDY / "orders"),
            extended=march(STUDY / "finish"),
        ),
        contact=dict(previous=contact(LOCAL / "morningControlCheck"), current=contact(STUDY / "contact")),
        air=dict(previous=flight(LOCAL / "airMorning"), current=flight(STUDY / "air")),
        definitions=dict(
            march="36 unopposed orders. 2 rosters x 3 orders x 6 presets. 20 slots per order. Completed = final personal leg finished or housed, no passenger credit. Near also includes <380 m. Extended doubles the time limit.",
            pausedRate="Fraction of eligible forward-unit ticks moving <=50 m from a checkpoint for >=10 s, outside 620 m, en route and not aboard. Includes tactical stops. Each trial is 110 s.",
            slots="Distinct forward slots reaching within 620 m, summed per scenario. Replacement in the same slot only counts once.",
            flight="Visible contacts in 72 fixed air missions. Gun and SAM cases include closer bait. firstRelease counts missions in which the initial shot targets the designated unit. Arrival is first passage within 2.5 km. Ranges are min, mean and max.",
        ),
    )
