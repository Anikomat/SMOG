from pathlib import Path
import sys, os, json, importlib.util, types
home=Path(__file__).resolve().parent
second="--second" in sys.argv
shift=30000 if second else 0
here=home/"second" if second else home
here.mkdir(exist_ok=True)
spec=importlib.util.spec_from_file_location("tac", home.parent/"tactics/train.py")
t=importlib.util.module_from_spec(spec)
spec.loader.exec_module(t)
t.HERE=here
t.args=types.SimpleNamespace(workers=6,timeout=220)
snapshot=home/"base.json"
if not snapshot.exists():
    snapshot.write_bytes((home.parents[1]/"godot/assets/validated_ai.json").read_bytes())
base=json.loads(snapshot.read_text())
cfg=base["tactics"]
ref=here/"reference.json"
t.save(ref,cfg)
os.environ["SMOG_FIXED_OPPONENT"]=ref.as_posix()
os.environ["SMOG_RULE_FREIGHT"]="1"
actor=t.Actor(0,.014 if second else .0018)
critic=t.Actor(0,.008)
for i,layer in enumerate(cfg["squad"]):
    for j,k in enumerate(["w","b"]):
        actor.params[2*i+j].flat[:]=layer[k]
def assess(path,seed,n):
    rows,_=t.roll(path,seed,n,"exercise")
    return rows
dev=assess(ref,821440+shift,24)
best=t.stats(dev)["score"]
print("baseline",t.stats(dev),flush=True)
log=[]
pick=0
for ep in range(1,9):
    current=here/f"squad{ep}.json"
    rows,data=t.roll(ref if ep==1 else here/f"squad{ep-1}.json",820000+shift+24*ep,24,"drill")
    counts,err=t.update(0,actor,critic,data)
    t.save(current,dict(cfg,squad=actor.export()))
    entry=dict(epoch=ep,samples=counts.tolist(),drift=err)
    if ep%2==0:
        val=assess(current,821440+shift,24)
        entry["validation"]=t.stats(val)
        if entry["validation"]["score"]>best:
            best=entry["validation"]["score"]
            pick=ep
    log.append(entry)
    print(ep,counts,entry.get("validation",{}).get("score"),pick,flush=True)
    t.save(here/"progress.json",log)
chosen=pick or max((r for r in log if "validation" in r),key=lambda r:r["validation"]["score"])["epoch"]
a=assess(ref,823040+shift,64)
b=assess(here/f"squad{chosen}.json",823040+shift,64)
assert [x['seed'] for x in a]==[x['seed'] for x in b]
delta=t.np.array([y["score"]-x["score"] for x,y in zip(a,b)])
ci=t.np.quantile(t.np.random.default_rng(491).choice(delta,(6000,len(a))).mean(axis=1),[.025,.975])
result=dict(selected=chosen,dev_pass=bool(pick),baseline=t.stats(a),candidate=t.stats(b),mean=float(delta.mean()),interval=ci.tolist(),wins=int((delta>0).sum()),losses=int((delta<0).sum()),episodes=192,samples=sum(sum(x["samples"]) for x in log))
t.save(here/"pairs.json",[a,b])
t.save(here/"report.json",result)
t.save(here/"candidate.json",dict(base,tactics=json.loads((here/f"squad{chosen}.json").read_text()),squad_finetune=chosen))
print(result,flush=True)
