"""Train two coordinated categorical actions with matched Godot rollouts."""
import argparse
import json
import os
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import subprocess
import sys
import time

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.dont_write_bytecode = True
sys.path.insert(0, str(HERE.parent / "neural"))
from train import Network, ENGINE, np, save

SHAPE = [32, 16, 12, 6]
METRICS = "damage alive progress touched present tight normal loose width support stranded".split()
INTENT = np.array([[.48,.38,.10,.02,.02], [.24,.24,.23,.14,.15], [.06,.10,.29,.26,.29]])
FORM = [.29, .19, .23]


def reward(m, t, d):
    # Half the previous density-only weight, since both heads now share credit.
    # Shape alone cannot win by remaining at spawn or losing slower members.
    attack = INTENT[t] @ m[:5]
    return (1 - FORM[d] - .10)*attack + FORM[d]*m[5+d] + .06*m[9] - .04*m[10]


class Actor(Network):
    """Reuse the existing three-layer tanh scorer and clipped Adam update."""
    def __init__(self, rng):
        self.params = []
        for a, b in zip(SHAPE, SHAPE[1:]):
            self.params.extend([rng.normal(size=(b,a))*np.sqrt(2/(a+b)), np.zeros(b)])
        self.reset(.01)

    def reset(self, lr):
        self.lr, self.step = lr, 0
        self.m = [np.zeros_like(p) for p in self.params]
        self.v = [np.zeros_like(p) for p in self.params]

    def policy(self, x):
        z = self.forward(x).reshape(-1, 2, 3)
        p = np.exp(z-z.max(axis=2, keepdims=True))
        return p / p.sum(axis=2, keepdims=True)

    def export(self):
        return dict(schema="intent-1", shape=SHAPE, layers=self.model(0)["layers"])

    def restore(self, model):
        if model.get("schema") != "intent-1" or model.get("shape") != SHAPE or len(model["layers"]) != 3:
            raise ValueError("Incompatible starting model")
        for idx, param in enumerate(self.params):
            data = np.asarray(model["layers"][idx//2][("w","b")[idx%2]], dtype=float)
            if not np.isfinite(data).all() or np.abs(data).max() > 100:
                raise ValueError("Invalid starting weights")
            param[:] = data.reshape(param.shape)


def labels(x):
    """Initial action preferences. Input contains only observations at decision time."""
    t, d = x[:,20:23].argmax(1), x[:,23:26].argmax(1)
    lead, near, crowd, lateral, ally, shot = x[:,26:].T
    march = x[:,10] > .025
    engaged = (x[:,14] > 0) | (ally > 0) | (shot > 0)
    fragile = (x[:,6] < .35) | (x[:,9] < .2)
    attack = np.ones(len(x), dtype=int)
    attack[(t == 0) & engaged] = 0
    attack[(t == 2) & march] = 2
    attack[(lead < -.38) & march & (shot == 0)] = 2
    attack[fragile & (shot > 0)] = 0
    form = np.ones(len(x), dtype=int)
    form[(d == 0) & ((near > .17) | (lead > .15) | (lateral > .35))] = 0
    form[(d == 2) & ((near < .55) | (crowd > .44))] = 2
    form[(near > .88) & (lead > .34)] = 0
    form[near < .11] = 2
    return np.eye(3)[np.stack([attack, form], axis=1)]


def prior(net, rng):
    # Every synthetic state appears under the nine intentions. Smoothed targets
    # preserve exploration when collecting the actual on-policy trajectories.
    n = 1024
    x = rng.random((n,32))
    x[:,:6] = np.eye(6)[rng.integers(4, size=n)]
    x[:,6:10] = np.sqrt(x[:,6:10])
    x[:,11:18] = x[:,11:18] > .5
    x[:,12] = 1-x[:,11]
    x[:,26] = 2*x[:,26]-1
    x[:,30:32] = x[:,30:32] > .5
    x = x.repeat(9, axis=0)
    x[:,20:23] = np.eye(3)[np.arange(len(x))//3 % 3]
    x[:,23:26] = np.eye(3)[np.arange(len(x)) % 3]
    y = labels(x)
    for _ in range(10):
        for idx in np.array_split(rng.permutation(len(x)), 36):
            net.backward(((net.policy(x[idx]) - (.75*y[idx]+.25/3))/len(idx)).reshape(-1,6))
    return float((net.policy(x).argmax(2) == y.argmax(2)).mean())


def worker(args, i, model, jobs):
    folder = args.out / ("worker%d" % i)
    folder.mkdir(parents=True, exist_ok=True)
    src = folder / "jobs.json"
    src.write_text(json.dumps(dict(model=model,jobs=jobs,varied=args.varied), allow_nan=False), encoding="utf8")
    cmd = [os.environ.get("GODOT",str(ENGINE)), "--headless", "--path", str(ROOT/"godot"),
           "--log-file", str(folder/"engine.log"), "-s", "res://tests/intent_training.gd",
           "--quit-after", "2", "--", src.as_posix(), "--sim-serial"]
    proc = subprocess.run(cmd, env=dict(os.environ,APPDATA=str(folder)), stdout=subprocess.PIPE,
                          stderr=subprocess.PIPE, timeout=600, creationflags=getattr(subprocess,"CREATE_NO_WINDOW",0))
    if proc.returncode or b"ERROR:" in proc.stderr or b"ERROR:" in proc.stdout:
        raise RuntimeError((proc.stderr[:1800]+proc.stdout[:500]).decode(errors="replace"))
    rows = {}
    for line in proc.stdout.splitlines():
        if line.startswith(b"RESULT "):
            j, metrics, samples = json.loads(line[7:])
            if j in rows or len(metrics) < 11 or not np.isfinite(metrics).all():
                raise ValueError("Invalid rollout")
            rows[j] = (metrics[:11],samples)
    if sorted(rows) != sorted(j[0] for j in jobs):
        raise RuntimeError("Missing battles: " + proc.stdout[:320].decode(errors="replace"))
    return rows


def collect(args, model, start, cases, modes):
    jobs = []
    for key in range(start, start+cases):
        for t in range(3):
            for d in range(3):
                for mode in modes:
                    jobs.append([len(jobs),key,t,d,mode,args.seed + key*1009 + len(jobs)])
    # Distribute the different battlefield costs evenly. Results are reordered by
    # job ID before learning, independent of process count and completion order.
    ids = np.random.default_rng(start).permutation(len(jobs))
    rows = {}
    with ThreadPoolExecutor(args.workers) as pool:
        futures = [pool.submit(worker,args,i,model,[jobs[j] for j in part])
                   for i,part in enumerate(np.array_split(ids,min(len(jobs),args.workers)))]
        for f in futures:
            rows.update(f.result())
    results = []
    for j,key,t,d,mode,seed in jobs:
        m,samples = rows[j]
        results.append(dict(key=key,t=t,d=d,mode=mode,seed=seed,m=m,
                            score=reward(m,t,d),samples=samples))
    return results


def update(net, rows, args, rng):
    # Leave-one-out return baseline within each matched seed + intent. Equal
    # trajectory weight avoids preferring policies that trigger more decisions.
    rewards = np.array([r["score"] for r in rows]).reshape(-1,args.repeats)
    adv = (rewards-rewards.mean(1,keepdims=True))*args.repeats/(args.repeats-1)
    adv = np.clip(adv.ravel()/max(adv.std(),1e-5),-3,3)
    data = []
    for row, a in zip(rows,adv):
        samples = row["samples"]
        if not samples:
            raise ValueError("No intent actions in training episode")
        data.extend((x,action,logp,a/len(samples)) for tick,uid,x,action,logp in samples)
    x,actions,old,A = map(np.asarray,zip(*data))
    actions = np.eye(3)[actions.astype(int)]
    A *= len(data)/len(rows)
    ref = net.policy(x)
    reconstructed = np.log((ref*actions).sum(2)).sum(1)
    error = float(np.abs(old-reconstructed).max())
    if not np.isfinite(error) or error > .001:
        raise RuntimeError(f"Godot and trainer log probabilities differ by {error}")
    for _ in range(4):
        for idx in np.array_split(rng.permutation(len(x)),max(1,len(x)//512)):
            p = net.policy(x[idx])
            ratio = np.exp(np.log((p*actions[idx]).sum(2)).sum(1)-old[idx])
            weight = A[idx]*ratio
            weight[((ratio > 1.2)&(weight > 0)) | ((ratio < .8)&(weight < 0))] = 0
            grad = weight[:,None,None]*(p-actions[idx]) + .12*(p-ref[idx])
            net.backward(grad.reshape(-1,6)/len(idx))
    final = net.policy(x)
    return dict(samples=len(x),max_logp_error=error,reward_std=float(rewards.std()),
                kl=float((ref*np.log(ref/final)).sum((1,2)).mean()),
                changed=float((ref.argmax(2)!=final.argmax(2)).mean()))


def mean(rows):
    vals = np.mean([r["m"] for r in rows],axis=0)
    return dict(zip(METRICS,vals),score=float(np.mean([r["score"] for r in rows])),
                shape=float(np.mean([r["m"][5+r["d"]] for r in rows])))


def comparison(rows):
    old, new = rows[::2], rows[1::2]
    if len(rows)%18 or not rows or any(
            (a["key"],a["t"],a["d"]) != (b["key"],b["t"],b["d"])
            for a,b in zip(old,new)):
        raise ValueError("Expected paired scenes with all nine orders")
    for start in range(0,len(old),9):
        scene = old[start:start+9]
        if len({r["key"] for r in scene}) != 1 or len({(r["t"],r["d"]) for r in scene}) != 9:
            raise ValueError("Scene must cover nine distinct combinations")
    delta = np.array([n["score"]-o["score"] for o,n in zip(old,new)])
    # Cluster by scene (all nine orders on the same map share conditions).
    paired = delta.reshape(-1,9).mean(1)
    return dict(pairs=len(old),scenes=len(paired),base=mean(old),candidate=mean(new),delta=float(delta.mean()),
                paired_se=float(paired.std(ddof=1)/np.sqrt(len(paired))) if len(paired)>1 else None)


def main(args):
    started = time.monotonic()
    rng = np.random.default_rng(args.seed)
    args.out.mkdir(exist_ok=True,parents=True)
    report = {"settings":{k:str(v) if isinstance(v,Path) else v for k,v in vars(args).items()},
              "epochs":[]}
    starting = json.loads(args.resume.read_text(encoding="utf8")) if args.resume else None
    if starting is not None:
        # Validate the reference even in a verification-only run. Both
        # halves must use fixed models throughout the paired comparison.
        Actor(np.random.default_rng(0)).restore(starting)
        save(args.out/"baseline.json",starting)
    if args.verify:
        best = json.loads(args.verify.read_text(encoding="utf8"))
    else:
        net = Actor(rng)
        if starting is not None:
            net.restore(starting)
        else:
            report["warm_fit"] = prior(net,rng)
        save(args.out/"warm.json",net.export())
        net.reset(args.lr)
        print("Warm fit",report.get("warm_fit","continued"),"workers",args.workers,flush=True)
        high = -np.inf
        for epoch in range(1,args.epochs+1):
            rows = collect(args,net.export(),args.start+(epoch-1)*args.cases,args.cases,[2]*args.repeats)
            stats = update(net,rows,args,rng)
            model = net.export()
            save(args.out/f"epoch{epoch}.json",model)
            validate = epoch % args.interval == 0 or epoch == args.epochs
            dev = None
            if validate and args.dev:
                dev = mean(collect(args,model,args.dev_start,args.dev,[1]))["score"]
            if validate and (dev is None or dev > high):
                best = model
                if dev is not None:
                    high = dev
                report["selected"] = epoch
                save(args.out/"candidate.json",best)
            stats.update(epoch=epoch,battles=len(rows),training=mean(rows)["score"],
                         dev=dev if args.dev else None,seconds=round(time.monotonic()-started,2))
            report["epochs"].append(stats)
            save(args.out/"progress.json",report)
            print(json.dumps(stats),flush=True)
    if args.test:
        if starting is not None:
            before = collect(args,starting,args.test_start,args.test,[1])
            after = collect(args,best,args.test_start,args.test,[1])
            if len(before)!=len(after):
                raise ValueError("Incomplete paired comparison")
            rows = [row for pair in zip(before,after) for row in pair]
        else:
            rows = collect(args,best,args.test_start,args.test,[0,1])
        report["test"] = comparison(rows)
        if args.varied:
            # Mirror the sampler's assignment of one variant per map seed.
            report["missions"] = {}
            for variant, name in enumerate(("advance","varied_advance","column")):
                part = [r for r in rows if (r["key"]%6+r["key"]//12)%3 == variant]
                if part:
                    report["missions"][name] = comparison(part)
        for key in ("t","d"):
            report[key] = []
            for i in range(3):
                subset = [r for r in rows if r[key]==i]
                report[key].append(dict(base=mean(subset[::2]),candidate=mean(subset[1::2])))
        report["combinations"] = []
        for t in range(3):
            for d in range(3):
                pairs = [r for r in rows if r["t"]==t and r["d"]==d]
                report["combinations"].append(dict(t=t,d=d,base=mean(pairs[::2]),candidate=mean(pairs[1::2])))
        save(args.out/"paired.json",rows)
        print(json.dumps(report["test"]),flush=True)
    report["seconds"] = round(time.monotonic()-started,2)
    save(args.out/"report.json",report)
    print("Report",args.out/"report.json",flush=True)


if __name__=="__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out",type=Path,default=HERE/"latest")
    parser.add_argument("--workers",type=int,default=6)
    parser.add_argument("--epochs",type=int,default=3)
    parser.add_argument("--cases",type=int,default=12)
    parser.add_argument("--repeats",type=int,default=2)
    parser.add_argument("--dev",type=int,default=6)
    parser.add_argument("--test",type=int,default=24)
    parser.add_argument("--test-start",type=int,default=2400)
    parser.add_argument("--lr",type=float,default=.0018)
    parser.add_argument("--seed",type=int,default=412693)
    parser.add_argument("--verify",type=Path)
    parser.add_argument("--resume",type=Path,help="Start from these weights and use them as the paired reference")
    parser.add_argument("--start",type=int,default=0)
    parser.add_argument("--dev-start",type=int,default=1200)
    parser.add_argument("--interval",type=int,default=1,help="Validate every N rounds and at the end")
    parser.add_argument("--varied",action="store_true",help="Vary starting depth, opposition and approach orders")
    args = parser.parse_args()
    args.out = args.out.resolve()
    if min(args.epochs,args.cases,args.workers)<1 or args.repeats<2 or min(args.dev,args.test)<0:
        parser.error("Invalid rollout settings")
    if args.interval < 1 or args.start < 0 or args.start+args.epochs*args.cases > args.dev_start or args.test_start < args.dev_start+args.dev:
        parser.error("Scene ranges must be disjoint")
    main(args)
