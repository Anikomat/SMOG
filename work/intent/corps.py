"""Run one real Godot battlefield per process, with paired self-play trajectories."""
import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import time

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.dont_write_bytecode = True
# The shared trainer imports work/neural/train.py using its original name.
spec = importlib.util.spec_from_file_location("intent_trainer", HERE / "train.py")
trainer = importlib.util.module_from_spec(spec)
spec.loader.exec_module(trainer)
Actor, np, save = trainer.Actor, trainer.np, trainer.save
ASSETS = ROOT / "godot/assets"
MAPS = [r["id"] for r in json.loads((ASSETS/"battlefields.json").read_text(encoding="utf8"))]
FIELDS = trainer.METRICS + ["cross", "concentration"]


def read(path):
    return json.loads(path.read_text(encoding="utf8"))


def model_from(path):
    model = read(path)
    Actor(np.random.default_rng(0)).restore(model)
    return model


def worker(args, name, jobs, model, baseline):
    folder = args.out / "workers" / name
    folder.mkdir(parents=True, exist_ok=True)
    src = folder / "jobs.json"
    stage = (jobs[0][2]+MAPS.index(name))%4 if args.hazards else 0
    src.write_text(json.dumps(dict(jobs=jobs,model=model,baseline=baseline,mixed=args.mixed,support_stage=stage), allow_nan=False), encoding="utf8")
    cmd = [os.environ.get("GODOT",str(trainer.ENGINE)), "--headless", "--path", str(args.project),
           "--log-file", str(folder/"engine.log"), "-s", "res://tests/corps.gd",
           "--quit-after", "2", "--", src.as_posix(), "--sim-serial"]
    proc = subprocess.run(cmd, env=dict(os.environ,APPDATA=str(folder)), stdout=subprocess.PIPE,
                          stderr=subprocess.PIPE, timeout=args.timeout,
                          creationflags=getattr(subprocess,"CREATE_NO_WINDOW",0))
    if proc.returncode or b"ERROR:" in proc.stderr or b"ERROR:" in proc.stdout:
        raise RuntimeError(name + ": " + (proc.stderr[:1500]+proc.stdout[:800]).decode(errors="replace"))
    expected = {job[0]:job for job in jobs}
    results = {}
    for line in proc.stdout.splitlines():
        if not line.startswith(b"RESULT "):
            continue
        j, meta, groups = json.loads(line[7:])
        _, mid, key, mode, seed, count, steps = expected[j]
        if j in results or any(meta[k] != v for k,v in
                               dict(map_id=mid,key=key,mode=mode,seed=seed,groups=count,
                                    initial=count*20,steps=steps).items()):
            raise ValueError(f"{mid} job {j} returned inconsistent metadata")
        if sorted((r[0],r[1]) for r in groups) != [(s,i) for s in range(2) for i in range(count)]:
            raise ValueError(f"{mid} job {j} incomplete groups")
        if stage == 3 and steps >= 70 and "impacts" in meta and (
                meta["denial"] == "rejected" or not meta["impacts"][key % 2]):
            raise ValueError(f"{mid} job {j} missing scheduled impact")
        rows = []
        for side, ordinal, t, d, m, samples in sorted(groups):
            t, d = int(t), int(d)
            if t not in range(3) or d not in range(3) or len(m)!=len(FIELDS) or not np.isfinite(m).all():
                raise ValueError(f"{mid} job {j} invalid metrics")
            score = .93*trainer.reward(m,t,d) + .07*m[11] - .24*m[12]
            rows.append(dict(side=int(side),ordinal=int(ordinal),t=t,d=d,m=m,score=score,samples=samples))
        results[j] = dict(meta=meta, rows=rows)
    if results.keys()!=expected.keys():
        raise RuntimeError(f"{name}: incomplete rollout {len(results)}/{len(jobs)}")
    return [results[j] for j in expected]


def play(args, model, baseline, key, training):
    modes = [2]*args.repeats if training else [0,1]
    tasks = {}
    games = {}
    with ThreadPoolExecutor(args.workers) as pool:
        for name in args.maps:
            # Both repeats have identical terrain, orders, counters and spawns.
            # Only the policy RNG changes. Deterministic tests swap controller sides.
            first = args.seed + key*1000 + MAPS.index(name)*100
            jobs = [[i,name,key,mode,first+(i if training else 0),args.groups,args.steps]
                    for i,mode in enumerate(modes)]
            tasks[pool.submit(worker,args,name,jobs,model,baseline)] = name
        for future in as_completed(tasks):
            name = tasks[future]
            matches = future.result()
            reference = matches[0]
            for match in matches[1:]:
                if any(match["meta"][k]!=reference["meta"][k] for k in ("points","spawned")) or any(
                    (a["t"],a["d"]) != (b["t"],b["d"]) for a,b in zip(match["rows"],reference["rows"])):
                    raise ValueError(f"{name}: initial state or orders changed across matched games")
            games[name] = matches
            print(f"key={key} {name} {len(matches)} games {len(games)}/{len(args.maps)} maps", flush=True)
    return [game for name in args.maps for game in games[name]]


def summary(rows):
    return dict(zip(FIELDS,np.mean([r["m"] for r in rows],axis=0)),
                score=float(np.mean([r["score"] for r in rows])),
                shape=float(np.mean([r["m"][5+r["d"]] for r in rows])))


def trajectories(games, args):
    # Give most credit to the individual group and a smaller share to its
    # army's relative performance. The point margin uses a bounded scale.
    matched = []
    for offset in range(0,len(games),args.repeats):
        pairs = games[offset:offset+args.repeats]
        margins = []
        for game in pairs:
            own = [np.mean([r["score"] for r in game["rows"] if r["side"]==s]) for s in (0,1)]
            p,q = game["meta"]["scores"]
            margins.append(.12*(own[0]-own[1]) + .03*np.tanh((p-q)/50))
        for group in zip(*(g["rows"] for g in pairs)):
            if not all(r["samples"] for r in group):
                continue
            for r,margin in zip(group,margins):
                # Optional curriculum pressure affects PPO only. Compare all
                # checkpoints with the same .24 coefficient in worker().
                credit = .85*r["score"] + (1-2*r["side"])*margin - args.overlap_extra*r["m"][12]
                matched.append(dict(score=credit,samples=r["samples"]))
    if not matched:
        raise ValueError("No matched group decisions")
    return matched


def compare(games):
    def totals(matches):
        fixed, new, deltas = [], [], []
        for game in matches:
            side = game["meta"]["mode"]
            old = [r for r in game["rows"] if r["side"]!=side]
            cand = [r for r in game["rows"] if r["side"]==side]
            fixed.extend(old)
            new.extend(cand)
            deltas.append(np.mean([r["score"] for r in cand])-np.mean([r["score"] for r in old]))
        # Two games with the same map and seed are one observation.
        paired = np.array(deltas).reshape(-1,2).mean(axis=1)
        return dict(matches=len(matches), groups=len(fixed)+len(new), pairs=len(paired),
                    baseline=summary(fixed),candidate=summary(new),delta=float(paired.mean()),
                    positive_pairs=int((paired>0).sum()),
                    paired_se=float(paired.std(ddof=1)/np.sqrt(len(paired))) if len(paired)>1 else None)
    result = totals(games)
    result["maps"] = {m:totals([g for g in games if g["meta"]["map_id"]==m])
                      for m in sorted({g["meta"]["map_id"] for g in games})}
    return result


def assess(args, model, baseline, start, cases, label):
    games = []
    for key in range(start,start+cases):
        games.extend(play(args,model,baseline,key,False))
    save(args.out/(label+".json"),games)
    return compare(games)


def checkpoint(args,net,rng,report):
    state = dict(model=net.export(),step=net.step,rng=rng.bit_generator.state,
                 m=[v.tolist() for v in net.m],v=[v.tolist() for v in net.v],report=report)
    save(args.out/"checkpoint.json",state)
    save(args.out/"progress.json",report)


def main(args):
    started = time.monotonic()
    args.out.mkdir(parents=True,exist_ok=True)
    rng = np.random.default_rng(args.seed)
    actor = Actor(rng)
    actor.reset(args.lr)
    path = args.out/"checkpoint.json"
    settings = {k:vars(args)[k] for k in ("seed","groups","steps","maps","repeats","lr","dev","interval","start")}
    if args.mixed:
        settings["mixed"] = True
    settings.update(hazards=args.hazards, concentration_cost=.24, project=str(args.project))
    if args.overlap_extra:
        settings["overlap_extra"] = args.overlap_extra
    if args.resume == "checkpoint":
        state = read(path)
        report = state["report"]
        if settings != report["settings"]:
            raise ValueError(f"Keep checkpoint settings when resuming: {report['settings']}")
        actor.restore(state["model"])
        actor.step = state["step"]
        rng.bit_generator.state = state["rng"]
        actor.m,actor.v = [[np.asarray(v) for v in state[k]] for k in ("m","v")]
        baseline = model_from(args.out/"baseline.json")
        if len(report["epochs"])>args.epochs:
            raise ValueError("Use --epochs with the desired total number of epochs")
    else:
        if path.exists():
            raise ValueError("Use --resume or choose a fresh --out directory")
        baseline = model_from(args.baseline)
        actor.restore(model_from(Path(args.resume)) if args.resume else baseline)
        report = dict(settings=settings,epochs=[],train_matches=0,train_groups=0,dev_matches=0,
                      dev_groups=0,selected=0,seconds=0)
        save(args.out/"baseline.json",baseline)
        if not args.verify:
            save(args.out/"initial.json",actor.export())
            checkpoint(args,actor,rng,report)
    elapsed = report["seconds"]
    if args.verify:
        best = model_from(args.verify)
    else:
        for epoch in range(len(report["epochs"])+1,args.epochs+1):
            key = args.start+epoch-1
            games = play(args,actor.export(),baseline,key,True)
            rows = trajectories(games,args)
            stats = trainer.update(actor,rows,args,rng)
            model = actor.export()
            save(args.out/f"epoch{epoch}.json",model)
            for game in games:
                for r in game["rows"]:
                    r["decisions"] = len(r.pop("samples"))
            del rows
            save(args.out/f"train{epoch}.json",games)
            groups = len(games)*args.groups*2
            stats.update(epoch=epoch,key=key,matches=len(games),groups=groups,
                         maps={name:summary([r for g in games if g["meta"]["map_id"]==name
                                             for r in g["rows"]]) for name in args.maps})
            report["train_matches"] += len(games)
            report["train_groups"] += groups
            if args.dev and (epoch%args.interval==0 or epoch==args.epochs):
                dev = assess(args,model,baseline,1000,args.dev,f"dev{epoch}")
                stats["dev"] = dev
                report["dev_matches"] += dev["matches"]
                report["dev_groups"] += dev["groups"]
                if report["selected"]==0 or dev["delta"]>report["best_delta"]:
                    report.update(selected=epoch,best_delta=dev["delta"])
            elif not args.dev:
                report["selected"] = epoch
            if report["selected"]==epoch:
                save(args.out/"candidate.json",model)
            report["epochs"].append(stats)
            report["seconds"] = elapsed+time.monotonic()-started
            checkpoint(args,actor,rng,report)
            print("Epoch",epoch,"matches",report["train_matches"],"samples",stats["samples"],
                  "KL",stats["kl"],"selected",report["selected"],flush=True)
        best = model_from(args.out/f"epoch{report['selected']}.json")
        save(args.out/"candidate.json",best)
    if args.test:
        report["test_start"] = args.test_start
        report["test"] = assess(args,best,baseline,args.test_start,args.test,"paired")
        print("Held out",report["test"]["pairs"],"paired delta",report["test"]["delta"],flush=True)
    report["seconds"] = elapsed+time.monotonic()-started
    save(args.out/"report.json",report)


if __name__=="__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out",type=Path,default=HERE/"corps")
    parser.add_argument("--project",type=Path,default=ROOT/"godot",help="Isolated, version-matched simulation and assets")
    parser.add_argument("--hazards",action="store_true",help="Cycle through ground, artillery, unlocked support and point-denial exercises")
    parser.add_argument("--overlap-extra",type=float,default=0.,help="Additional per-group overlap cost on training trajectories only")
    parser.add_argument("--maps",nargs="+",choices=MAPS,default=MAPS)
    parser.add_argument("--groups",type=int,default=10,help="Groups per side")
    parser.add_argument("--steps",type=int,default=200)
    parser.add_argument("--workers",type=int,default=8)
    parser.add_argument("--epochs",type=int,default=12)
    parser.add_argument("--repeats",type=int,default=2)
    parser.add_argument("--start",type=int,default=0)
    parser.add_argument("--dev",type=int,default=1,help="Paired seeds per map at each selection")
    parser.add_argument("--interval",type=int,default=4)
    parser.add_argument("--test",type=int,default=1,help="Held-out paired seeds per map")
    parser.add_argument("--test-start",type=int,default=2000)
    parser.add_argument("--mixed",action="store_true",help="Shuffle kits and orders independently on the two sides")
    parser.add_argument("--lr",type=float,default=.00045)
    parser.add_argument("--seed",type=int,default=412693)
    parser.add_argument("--timeout",type=int,default=3600)
    parser.add_argument("--baseline",type=Path,default=ASSETS/"intent_policy.json")
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--resume",nargs="?",const="checkpoint",metavar="MODEL",
                       help="Continue weights, or restore --out checkpoint when no path is given")
    group.add_argument("--verify",type=Path,help="Only test this model against the fixed baseline")
    args = parser.parse_args()
    args.project = args.project.resolve()
    args.out = args.out.resolve()
    if len(set(args.maps))!=len(args.maps) or not 9<=args.groups<=20:
        parser.error("Specify distinct maps and 9..20 groups per side")
    if not 0. <= args.overlap_extra <= 1.:
        parser.error("Additional training overlap cost must be in [0, 1]")
    if not 2<=args.repeats<=99 or min(args.steps,args.workers,args.epochs,args.interval,args.timeout,args.lr)<=0:
        parser.error("Invalid rollout configuration")
    if min(args.start,args.dev,args.test)<0 or args.dev>1000 or args.start+args.epochs>1000 or args.test_start<2000:
        parser.error("Keep train, development and test scenes disjoint")
    main(args)
