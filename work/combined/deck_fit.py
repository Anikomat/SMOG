"""Two-sided deck-constrained PPO. Run against a frozen Godot simulation."""
from pathlib import Path
import argparse, random, shutil
import scale_fit as fit
from merge_deployment import stage_models

MAPS = ["plains","crossing","basin","west","lake","freight","four_lakes","moscow"]
START = [0,1,2,7,11,3,4,19,20,5,8,18]
KEYS = [0,2,3,4]

def sheet(kind,seed):
    rng=random.Random(seed)
    if kind==0: cards=START.copy()
    elif kind==1: cards=[x+63 for x in START]
    elif kind in (2,3):
        base=63*(kind-2)
        cards=[base+role+rng.choice([21,0,0,42]) for role in range(21)]
        cards.extend(1000+(kind-2)*12+j for j in [0,5,7])
    else:
        roles=[0,1,2,3,5,7,8,11,19,20,6,12,17,9,18,10,4,14,15,16]
        if kind==5: roles=roles[:12]
        if kind==6: roles=[0,1,2,3,7,8,9,10,11,12,13,18,19,20,0,2,5]
        if kind==7: roles=[0,6,7,8,3,1,4,5,17,14,19,20,0,6,7,16]
        cards=[]
        for role in roles:
            options=[x+role for x in range(0,126,21) if x+role not in cards]
            cards.append(rng.choice(options))
        if kind!=5: cards.extend(1000+j for j in rng.sample(range(24),4))
    assert len(cards)<=24 and len(set(cards))==len(cards)
    return cards+[-1]*(24-len(cards))

def cases(start,n,train=False,field=False):
    jobs=[]
    for i in range(n):
        seed=start+i
        k=(i+start//100)%8
        cards=sheet(k,seed)
        # The exact same cards on both sides in a mirror, or one frozen
        # opposing deck. Swap policy ownership, never map sides, at evaluation.
        other=sheet((k+3)%8,seed+721) if train and i>=n//2 else cards
        terrain=MAPS[i%8] if field else ["arena","central","arena","twin"][(i+start//100)%4]
        if train and i>=n-4: terrain=MAPS[(i+start//100)%8]
        for side in ([-1] if train else [0,1]):
            jobs.append(dict(seed=seed,side=side,map=terrain,legacy=False,
                 cash=[1440,1800,2160,2520][(i//2+start//100)%4] if train else 2160,
                 ticks=(540 if i%2==0 else 620) if train else (1000 if field else 720),
                 decks=[cards,other],rate=1.,capture_log=not train,enforce_base=False))
    return jobs

def stage(root,workers):
    project=root/"snapshot"
    src=fit.ROOT/"godot"
    if not project.exists():
        project.mkdir(parents=True)
        paths=["assets/*.json","sim/*.gd","native/smog.*",".godot/extension_list.cfg"]
        for m in fit.load(src/"assets/battlefields.json"):
            if m["folder"]:paths.append("assets/"+m["folder"]+"/*.json")
        (project/"project.godot").write_text('config_version=5\n[application]\nconfig/name="SMOGDeckAI"\n[threading]\nworker_pool/max_threads=2\n')
        for pattern in paths+["tests/"+k+".gd" for k in ("arenas","frontage_score","economy_arena","check_bundle","order_assertions")]:
            for p in src.glob(pattern):
                dst=project/p.relative_to(src)
                dst.parent.mkdir(exist_ok=True,parents=True)
                shutil.copy2(p,dst)
    def asset(name):return fit.load(project/f"assets/{name}.json")
    model=asset("validated_ai")
    model.update(formation=asset("formation_policy"),economy=asset("air_policy")["economy"])
    fit.save(root/"baseline.json",model)
    (root/"workers.txt").write_text(str(workers))
    return model

def run(root,workers):
    policy=stage(root,workers)
    target=root/"run"
    heads={i:fit.Head(i,policy,lr) for i,lr in zip(KEYS,[.0011,.00085,.006,.00036])}
    def simulate(label,jobs):
        return fit.generate(target,label,policy,jobs,project=root/"snapshot",shard_size=1,serial=True)
    history=[]
    for epoch in range(1,7):
        rows,samples=simulate(f"train{epoch:02d}",cases(75150000+epoch*100,16,train=True))
        record=dict(epoch=epoch,stats=fit.describe(rows))
        for i,h in heads.items():
            record[fit.NAMES[i]]=h.fit(samples[i])
            h.export(policy)
        history.append(record)
        fit.save(target/f"model{epoch:02d}.json",policy)
        fit.save(target/"learning.json",history)
        print("fit",epoch,record["stats"],flush=True)
        if epoch in (3,6):
            rows,_=simulate(f"dev{epoch:02d}",cases(75200000,8))
            record["dev"]=fit.compare(rows)
            fit.save(target/"learning.json",history)
            print("dev",epoch,record["dev"]["quality"],flush=True)
    chosen=max((h for h in history if "dev" in h),key=lambda h:h["dev"]["quality"]["diff"])
    ep=chosen["epoch"]
    policy=fit.load(target/f"model{ep:02d}.json")
    fit.save(target/"selection.json",dict(epoch=ep,dev=chosen["dev"]))
    print("frozen epoch",ep,flush=True)
    results={}
    combined=[]
    for label,scenario in [("maps",cases(75300000,8,field=True)),("holdout",cases(75400000,16))]:
        rows,_=simulate(label,scenario)
        combined.extend(rows)
        results[label]=fit.compare(rows)
        results["pooled"]=fit.compare(combined)
        fit.save(target/"test.json",results)
        print(label,results[label]["quality"],results[label]["scores"],flush=True)
    dest=root/"candidate"
    if not dest.exists():
        stage_models(target,root/"snapshot/assets",dest,[fit.NAMES[i] for i in KEYS])
        for name in ("formation_policy","validated_ai","air_policy"):
            p=dest/(name+".json")
            data=fit.load(p)
            tag=f"deck24-ppo-{ep:02d}"
            if name=="validated_ai":
                data["run"]=tag
                data["promotion"]={"status":"candidate","parent":fit.load(root/"baseline.json")["run"]}
            elif name=="air_policy":
                data["economy"].update(label=tag,objective="deck24-joint")
            else:data["label"]=tag
            fit.save(p,data)

if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("output",type=Path)
    parser.add_argument("--workers",type=int,default=8)
    args=parser.parse_args()
    run(args.output.resolve(),args.workers)
