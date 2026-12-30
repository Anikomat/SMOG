"""Compact, shareable evidence from the local run directory. No machine paths.

Run after compare.py. --preview uses only finished jobs and never replaces the
checked-in evidence. The permanent report requires the shipped weights.
"""

import argparse
import hashlib
import json
import re
import statistics as stats
import zipfile
from pathlib import Path

from outcomes import scenarios

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
LOCAL = HERE / "local"
POLICY = ROOT / "godot/assets/formation_policy.json"
DEV = ("fieldsRules", "fields02", "fields03", "fields04", "fields05", "fieldsGuard", "mix02", "mixGuard")
PROVISIONAL = ("holdField", "holdRule", "holdUnseen", "holdArena", "end01")
FINAL = ("fieldFinal", "ruleFinal", "unseenFinal", "arenaFinal", "endFinal")
SHIPPED = ("fieldRelease", "ruleRelease", "unseenRelease", "arenaShip", "endShip")
FIELDS = ("scores", "loss", "tk", "short", "picked", "dropped")


def digest(p):
    with p.open("rb") as fp:
        return hashlib.file_digest(fp, "sha256").hexdigest()


def read(p):
    return json.loads(p.read_text(encoding="utf8"))


def lines(p):
    return [json.loads(s) for s in p.read_text(encoding="utf8").splitlines()]


def job(path):
    return read(path / "worker00/jobs.json")[0]


def summarise(r):
    score = r["metrics"]["scores"]
    return dict(
        games=r["matches"],
        ticks=r["ticks"],
        completed=r["completed"],
        wins=r["wins"],
        defeats=r["defeats"],
        ahead=score["games"]["ahead"],
        level=score["games"]["level"],
        behind=score["games"]["behind"],
        metrics={
            k: [r["metrics"][k][a] for a in ("learner", "opponent", "delta")] + r["metrics"][k]["interval"]
            for k in FIELDS
        },
        rates=r["rates"],
    )


def paired(name):
    d = LOCAL / name
    results = read(d / "report.json")
    cfg = results["config"]
    r = results["totals"]
    seeds = cfg["seeds"]
    assert seeds == list(range(min(seeds), max(seeds) + 1))
    assert r["matches"] == len(seeds) * 2 and cfg["source"] == (d / "snapshot.txt").read_text().strip()
    setup = job(d)
    trial = setup["policy"]
    if trial:
        f = d / "project/trial.json" if trial.startswith("res://") else Path(trial)
    else:
        f = d / "project/assets/formation_policy.json"
    model = "rules" if setup["modes"][0] == 1 else read(f)["label"]
    if name in FINAL + SHIPPED:
        assert digest(f) == digest(POLICY)
    out = dict(
        run=name,
        model=model,
        source=cfg["source"],
        data=digest(d / "episodes.jsonl"),
        against="5+5" if cfg["opponent"] == 0 else "rules",
        horizon=setup["horizon"],
        seeds=[min(seeds), max(seeds)],
        **summarise(r),
    )
    if name in FINAL + SHIPPED:
        out["kits"] = r["kits"]
        out["openings"] = r["openings"]
        out["maps"] = {
            k: dict(
                games=x["matches"],
                score=x["metrics"]["scores"]["delta"],
                loss=x["metrics"]["loss"]["delta"],
                tk=x["metrics"]["tk"]["delta"],
                walk=[x["rates"][side]["footMarch"] for side in ("learner", "opponent")],
                ride=[x["rates"][side]["aboard"] for side in ("learner", "opponent")],
            )
            for k, x in results.get("by_map", {}).items()
        }
    if name in SHIPPED:
        rows = lines(d / "episodes.jsonl")
        assert len(rows) == r["matches"]
        # Keep learner/opponent order even when they swap spawn sides.
        out["air"] = {}
        for j, side in enumerate(("learner", "opponent")):
            wings = [x["air_ops"][int(x["side"]) ^ j] for x in rows]
            out["air"][side] = {
                k: round(sum(a[k] for a in wings), 3)
                for k in (
                    "launched",
                    "returned",
                    "lost",
                    "refits",
                    "refill_paid",
                    "strikes",
                    "flak_strikes",
                    "support",
                    "manpads",
                    "gun",
                    "sam",
                    "interceptions",
                )
            }
    if name.startswith("end"):
        out["records"] = [
            dict(
                seed=int(x["seed"]),
                map=x["map"],
                side=int(x["side"]),
                scores=x["scores"],
                ticks=x["ticks"],
                winner=x["winner"],
            )
            for x in lines(d / "episodes.jsonl")
        ]
        assert len(out["records"]) == r["completed"]
    return out


def mirror(name):
    d = LOCAL / name
    rows = lines(d / "episodes.jsonl")
    assert all(
        x["modes"] == [2, 2] and x["cash"] == 2160 and x["rate"] == 1 and x["map"] == "freight" for x in rows
    )
    assert len(set(x["seed"] for x in rows)) == len(rows)
    if name in ("freightCheck", "freightShip"):
        assert digest(d / "project/assets/formation_policy.json") == digest(POLICY)
    delta = [r["scores"][0] - r["scores"][1] for r in rows]
    return dict(
        source=(d / "snapshot.txt").read_text().strip(),
        data=digest(d / "episodes.jsonl"),
        games=len(rows),
        blueAhead=sum(x > 0 for x in delta),
        redAhead=sum(x < 0 for x in delta),
        meanGap=round(stats.mean(delta), 3),
        records=[[int(x["seed"]), x["ticks"], *x["scores"], x["winner"]] for x in rows],
    )


def compare_pace(path):
    rounds = lines(path)
    assert len(rounds) == 96
    rv = []
    for i in range(3):
        r = [row for row in rounds if row["tempo"] == i]
        assert len({(x["seed"], x["side"]) for x in r}) == 32 == len(r)
        assert all(
            x["arrival"] >= 0 and x["steps"] == 1200 and x["solo"] + x["together"] == x["departures"]
            for x in r
        )

        def mean(k, scale=1, group=r):
            return round(stats.mean(x[k] for x in group) * scale, 3)

        fills = sum(x["departures"] - 10 for x in r)
        solo = sum(x["solo"] for x in r)
        rv.append(
            dict(
                games=len(r),
                replaced=fills,
                solo=solo,
                soloRate=round(solo / fills, 4),
                arrivalSeconds=mean("arrival", 0.2),
                first10Seconds=mean("first_pack"),
                ownedSeconds=mean("owned", 0.2),
                contestedSeconds=mean("disputed", 0.2),
                presence=mean("near", 1 / 1200),
                firedInLast10=mean("fire", 1 / 1200),
                loss=mean("loss"),
                spent=mean("spent"),
            )
        )
    return dict(data=digest(path), results=rv)


def inspection(prefix):
    tests = (LOCAL / (prefix + ".log")).read_bytes()
    report = tests.decode("utf16" if tests.startswith(b"\xff\xfe") else "utf-8-sig")
    assert "FAIL " not in report and "SCRIPT ERROR" not in report
    passed = re.findall(r"^(\w+) OK ", report, flags=re.M)
    assert passed and len(set(passed)) == len(passed)
    return passed


def editor_proof(library, cards):
    cache = ROOT / "work/portraits/local/workflows"
    expected = read(cache / "recipes.json")
    assert len(expected) == len(cards) == 72
    api, files = hashlib.sha256(), hashlib.sha256()
    rerendered = []
    for row, recipe in zip(cards, expected, strict=True):
        key = row["key"]
        assert key == recipe["key"]
        for variant, filename in (("ink", "ink.json"), ("full", "workflow.json")):
            pub = library / recipe["path"] / filename
            prompt = cache / "roundtrip" / (key + "_" + variant + ".json")
            assert read(prompt) == recipe[variant]
            nodes = {node["id"]: node for node in read(pub)["nodes"]}
            assert nodes[23]["widgets_values"][0].split(" / ")[2] == row["name"]
            assert nodes[21]["type"] == ("LoadImage" if variant == "ink" else "VAEDecode")
            assert nodes[23]["type"] == "SMOGCardInk"
            if variant == "full":
                assert nodes[7]["type"] == "ControlNetLoader"
                assert nodes[13]["type"] == "SMOGPrintRGB"
                assert nodes[18]["type"] == "TextEncodeQwenImage21"
                assert all(nodes[i]["widgets_values"][1] == "fixed" for i in (10, 20))
            files.update(pub.read_bytes())
            api.update(prompt.read_bytes())
            result = cache / "proof" / (key + "_" + variant + ".json")
            if variant == "full" and not result.exists():
                continue
            test = read(result)
            assert all(v["same"] for v in test.values())
            assert [test[i]["output"] for i in ("24", "25")] == row["hashes"]["grids"]
            if variant == "full":
                assert len(test) == 4 and test["12"]["same"] and test["22"]["same"]
                rerendered.append(row["name"])
    assert {"T-72B", "ZSU-23M", "AKM", "MiG-29S"} <= set(rerendered)
    assert digest(library / "启动制图.cmd") == digest(ROOT / "work/portraits/editor.cmd")
    return dict(
        graphs=2 * len(cards),
        graphDigest=files.hexdigest(),
        apiDigest=api.hexdigest(),
        pixelPass=len(cards),
        fullPass=rerendered,
        gallery=digest(library / "index.html"),
    )


def portraits():
    from PIL import Image

    source = ROOT / "work/portraits"
    library = ROOT / "outputs/兵牌"
    proof = read(source / "selection.json")
    training = read(source / "training.json")
    catalog = read(library / "cards.json")
    assert len(catalog) == len(proof["cards"]) == 72
    assert proof["network"] == digest(source / "ink.safetensors") == training["digest"]
    for i, (slot, row) in enumerate(zip(proof["cards"], catalog, strict=True)):
        era, role = divmod(i, 24)
        assert (row["era"], row["role"]) == (era, role)
        assert slot["key"] == f"{era}_{role}" and slot["name"] == row["name"]
        path = library / row["path"]
        assert slot["hashes"]["source"] == digest(path / "photo.png")
        assert row["psd"] == digest(path / "source.psd")
        assert slot["hashes"]["layout"] == digest(path / "control.png")
        for size, (w, h) in enumerate(((144, 82), (60, 34))):
            with Image.open(path / f"{w}.png") as artwork:
                assert artwork.size == (w, h)
                assert (
                    hashlib.sha256(artwork.convert("RGB").tobytes()).hexdigest()
                    == slot["hashes"]["grids"][size]
                )
    for size in (0, 1):
        assert len({slot["hashes"]["grids"][size] for slot in proof["cards"]}) == 72
    sheets = {}
    for filename in ("portraits.png", "chips.png"):
        image = digest(ROOT / "godot/assets" / filename)
        assert image == digest(library / filename) == digest(ROOT / "work/delivery/stage/assets" / filename)
        sheets[filename] = image
    captures = {}
    for era in ("70s", "80s", "90s"):
        file = era + ".png"
        assert digest(library / file) == digest(LOCAL / "screens/3d/card_sheet" / file)
        captures[era] = digest(library / file)
    for prefix in ("checkedArt", "checkedArt2"):
        text = (ROOT / "work/pixels/logs" / (prefix + "-card_sheet.log")).read_text(encoding="utf8")
        assert "CATALOGUE checks 438 failures 0" in text
    return dict(
        total=72,
        sheets=sheets,
        captures=captures,
        selection=digest(source / "selection.json"),
        pixelTraining=training,
        editor=editor_proof(library, proof["cards"]),
    )


def cover_validation():
    pair = LOCAL / "timing/paired"
    old = digest(pair / "godot/sim/defilade.gd")
    current = digest(pair / "godot/sim/faster.gd")
    assert old != current == digest(ROOT / "godot/sim/defilade.gd")
    result = (pair / "test.log.out").read_text(encoding="utf8")
    assert "DIFF " not in result
    comparisons = []
    for count in (200, 1000, 2000):
        case = read(pair / f"{count}.json")
        assert case["units"] == count and case["ticks"] == 40
        assert f"ALL EQUAL {count} " in result
        for key in ("whole", "cover"):
            a, b = case[key]
            assert len(a) == len(b) == 35 and min(a + b) > 0
            case[key + "MeanDeltaMs"] = round(stats.mean(y - x for x, y in zip(a, b, strict=True)), 3)
        comparisons.append(case)
    trace = digest(LOCAL / "freight-live.jsonl")
    assert trace == digest(LOCAL / "freight-prior.jsonl")
    rows = lines(LOCAL / "freight-live.jsonl")
    assert len(rows) == 1500 and [v["t"] for v in rows] == list(range(5, 7501, 5))
    reports = [
        (LOCAL / case / "run.log").read_text(encoding="utf8").strip().splitlines()[-5:]
        for case in ("continuityRelease", "verifiedMatch")
    ]
    before, after = reports
    assert before[0].partition(" ms median")[0] == after[0].partition(" ms median")[0]
    assert before[1:] == after[1:] and "CONTINUITY checks 889081 failures 0" in after
    return dict(
        before=old,
        after=current,
        trace=trace,
        freightSamples=len(rows),
        sampleStep=5,
        warmup=5,
        units="ms per tick, alternating order [before, after], whole includes snapshot",
        paired=comparisons,
        original=before[0],
    )


def qa():
    inspections = {
        x: inspection(x)
        for x in (
            "checked",
            "checked2",
            "checked3",
            "heavy",
            "orders2",
            "orders3",
            "checkedArt",
            "checkedArt2",
        )
    }
    assert [len(a) for a in inspections.values()] == [37, 9, 9, 1, 1, 1, 1, 1]
    package = ROOT / "work/delivery"
    launches = {}
    for mode in ("full", "gl", "smoke", "stress"):
        log = (package / ("qa-" + mode) / "run.log").read_text(encoding="utf8")
        assert not re.search(r"SCRIPT ERROR|QA_FAIL|WARNING:|ERROR:", log)
        assert "FIELD3D active" in log and (mode == "smoke" or "QA_DONE issues=0" in log)
        launches[mode] = re.findall(r"QA_OK (\w+) ", log) or ["boot"]
        if mode == "full":
            assert "QA_COMMANDS slots 10" in log and "QA_WINDOW false restored" in log
            assert set(launches["full"]) == {"scene" + str(i) for i in range(6)} | {"custom"}
    for mode in ("play", "match"):
        log = (package / ("qa-" + mode) / "run.log").read_text(encoding="utf8")
        assert "FIELD3D active" in log and not re.search(r"SCRIPT ERROR|QA_FAIL|FAIL |WARNING:|ERROR:", log)
        if mode == "play":
            assert "FIELD ORDERS checks 48 failures 0" in log

            def markers(txt):
                return [
                    x
                    for x in txt.splitlines()
                    if re.match("ORDER LINE|PLAY STEP|FADED GUN FRAMES|FIELD ORDERS [0-9]+ peaks", x)
                ]

            launches[mode] = markers(log)
            assert len(launches[mode]) == 9 and "FIELD ORDERS 1350" in launches[mode][-1]
            assert re.search(r"FADED GUN FRAMES [1-9]", log)
            for script in ("orders2", "orders3"):
                test = (ROOT / "work/pixels/logs" / (script + "-field_orders.log")).read_text(encoding="utf8")
                assert "FIELD ORDERS checks 50 failures 0" in test
                assert markers(test) == launches[mode]
        else:
            assert "QA_DONE issues=0" in log
            assert re.search(r"QA_TARGET 18\d\d selected flight \d+ AA corners [34]", log)
            launches[mode] = [
                r for r in log.splitlines() if r.startswith(("QA_STAGE", "QA_TARGET", "QA_VICTORY"))
            ]
            assert launches[mode][-1].startswith("QA_VICTORY")
    exe = digest(package / "dist/Play.exe")
    bundle = ROOT / "outputs/试玩包/Windows-x64.zip"
    assert digest(LOCAL / "unpacked/Play.exe") == exe
    with zipfile.ZipFile(bundle) as z:
        assert z.namelist() == ["Play.exe"]
        with z.open("Play.exe") as game:
            assert hashlib.file_digest(game, "sha256").hexdigest() == exe
    perf = (ROOT / "work/pixels/logs/heavy-suite.log").read_text(encoding="utf8").splitlines()
    timings = [line for line in perf if re.match(r"\d+ (simulation|squads)", line)]
    assert len(timings) == 6 and "FAILURES 0" in perf
    report = (LOCAL / "verifiedMatch/run.log").read_text(encoding="utf8")
    assert "failures 0" in report and "winner -1" not in report
    clip = read(LOCAL / "reel/record.json")
    assert clip["frames"] == 1260 and clip["duration"] == 42
    assert clip["sha256"] == digest(ROOT / "outputs/持续战斗群/SMOG-河湾货场.mp4")
    return dict(
        suites=inspections,
        cover=cover_validation(),
        launches=launches,
        gameReport=report.strip().splitlines()[-5:],
        exe=exe,
        zip=digest(bundle),
        benchmark=timings,
        clip=clip,
    )


def run(preview):
    fit = read(LOCAL / "pack02/fit.json")
    model = read(POLICY)
    assert digest(LOCAL / "pack02/kit-2.25.json") == digest(POLICY)
    assert sum(x["matches"] for x in fit["inputs"]) == model["training"]["matches"]
    assert sum(x["decisions"] for x in fit["inputs"]) == model["training"]["decisions"]
    for x in fit["inputs"]:
        assert x["samples"] == digest(LOCAL / x["name"] / "episodes.jsonl")
        x["seeds"] = [min(x["seeds"]), max(x["seeds"])]
    data = dict(
        schema="smog-validation-2",
        engine="Godot 4.5.1",
        model=dict(
            name=model["label"],
            sha256=digest(POLICY),
            parameters=len(model["weights"]),
            crossValidation=fit["best"],
            folds=fit["folds"],
            inputs=fit["inputs"],
        ),
        metricOrder=["candidate", "opponent", "delta", "paired CI 2.5%", "paired CI 97.5%"],
        randomMaps={
            m: read(LOCAL / "unseen" / m / "map.json")["generator"] for m in ("fir", "farm", "valley", "flat")
        },
        measured=dict(
            march="moving dismounted infantry with >780 m to final goal / non-staging front infantry samples",
            sampling="every 10 simulation ticks, 5 ticks per second",
            scores="VP at horizon or victory, candidate minus opponent",
            loss="value of ground losses",
            tk="friendly fire cost",
            pace="16 seeds, each side vs coordinated, same roster, 240 s, one order, no forced loss",
            solo="first departures of replacements alone / all replacements departed",
            mirror="seed, ticks, blue VP, red VP, winner (-1 pending, 0 blue, 1 red, 2 draw)",
        ),
    )
    for key, runs in [
        ("development", DEV),
        ("priorTiming", PROVISIONAL),
        ("beforeOrders", FINAL),
        ("final", SHIPPED),
    ]:
        data[key] = {n: paired(n) for n in runs if not preview or (LOCAL / n / "report.json").exists()}
    for comparison in data["final"].values():
        start, stop = comparison["seeds"]
        assert not any(not (stop < i["seeds"][0] or i["seeds"][1] < start) for i in fit["inputs"])
    data["balance"] = {
        n: mirror(n)
        for n in ("freightMirror", "freightFull", "freightCheck", "freightShip")
        if not preview or (LOCAL / n / "episodes.jsonl").exists()
    }
    data["pace"] = {}
    for key, source in [
        ("base", LOCAL / "tempo/preliminary.jsonl"),
        ("combat", LOCAL / "tempoAlt1/work/ingame/local/tempo/matches.jsonl"),
        ("fixed", LOCAL / "tempoAlt2/work/ingame/local/tempo/matches.jsonl"),
        ("replay", LOCAL / "tempo/matches.jsonl"),
    ]:
        if not preview or (source.exists() and len(lines(source)) == 96):
            data["pace"][key] = compare_pace(source)
    if "replay" in data["pace"]:
        assert data["pace"]["replay"] == data["pace"]["combat"]
    data["missions"] = scenarios()
    pace = LOCAL / "tempoRelease"
    data["shippedPace"] = read(pace / "report.json")
    assert set(data["shippedPace"]) == {"base", "combat", "fixed"}
    for k, group in data["shippedPace"].items():
        assert group == dict(rules=group["rules"], **compare_pace(pace / (k + ".jsonl")))
    if not preview:
        data["qa"] = qa()
        data["art"] = portraits()
    dest = LOCAL / "draft.json" if preview else HERE / "validation.json"
    dest.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf8", newline="\n")
    print(dest.name, dest.stat().st_size, "bytes, groups", list(data["final"]), list(data["balance"]))


if __name__ == "__main__":
    args = argparse.ArgumentParser()
    args.add_argument("--preview", action="store_true")
    run(args.parse_args().preview)
