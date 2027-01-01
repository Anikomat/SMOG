"""Two-sided group PPO in parallel headless Godot matches."""
import os,sys,json,argparse,subprocess,time,hashlib
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
os.environ["OPENBLAS_NUM_THREADS"]="1"
HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[1]
sys.path.insert(0,str(HERE.parent/"neural"))
from train import Network,save,ENGINE,np,RNG
LIVE=ROOT/"godot/assets/validated_ai.json"

class Scorer(Network):
    def __init__(self,lr):
        super().__init__(lr)
        self.params=[]
        for a,b in [(20,16),(16,12),(12,1)]:
            self.params.extend([RNG.normal(size=(b,a))*np.sqrt(2/(a+b)),np.zeros(b)])
        self.m=[np.zeros_like(p) for p in self.params]
        self.v=[np.zeros_like(p) for p in self.params]
    def export(self,epoch):
        return dict(schema="mission1",epoch=epoch,layers=self.model(epoch)["layers"])

def prior(net):
    # Warm-start relative mission values. No absolute position, side, seed
    # or map ID is presented to either network.
    x=RNG.random((384,20))
    x[:,[1,2,3,4,5,6,8,11,15,16,19]]=x[:,[1,2,3,4,5,6,8,11,15,16,19]]>.5
    x[:,2]*=1-x[:,1]
    x[:,19]*=x[:,6]
    x[:,8]=(x[:,0]<.16)
    x[:,17]=(x[:,17]-.4)*x[:,16]
    x[:,18]*=x[:,16]*.35
    d,own,enemy,pay,deny,busy,same,threat,here,risk,org,cut,mobile,engaged,size,wide,column,gain,cost,stay=x.T
    y=(-3.6*d-1.9*own+2.1*own*threat+.6*enemy+.7*pay+.35*deny-2.7*busy
       +.7*same+.6*stay+here*.8-.45*risk-.48*threat+wide*(size-.52)
       -.9*column+4.8*gain-2*cost+.48*column*mobile)
    net.backward(((net.forward(x).ravel()-y)/len(x))[:,None])

def load(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def worker(project,folder,model,mode,spec):
    kind,first,n,ticks=spec
    root=folder/f"{kind}-{first:08d}"
    root.mkdir(parents=True,exist_ok=True)
    out=root/"games.json"
    job=dict(model=hashlib.sha256(model.read_bytes()).hexdigest(),mode=mode,kind=kind,first=first,n=n,ticks=ticks)
    if out.exists():
        if load(root/"job.json")!=job: raise ValueError(f"Training setup changed in {root}")
        batch=load(out)
    else:
        save(root/"job.json",job)
        raw=root/"pending.json"
        cmd=[str(ENGINE),"--headless","--path",str(project),"--log-file",str(root/"worker.log"),
             "--script","res://tests/selfplay.gd","--quit-after","2","--",model.as_posix(),raw.as_posix(),str(first),str(n),mode,kind,str(ticks)]
        proc=subprocess.run(cmd,cwd=ROOT,env=dict(os.environ,APPDATA=str(root)),stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT,timeout=1200,creationflags=getattr(subprocess,"CREATE_NO_WINDOW",0))
        (root/"console.log").write_bytes(proc.stdout)
        if proc.returncode or b"ERROR:" in proc.stdout or b"FAIL " in proc.stdout:
            raise RuntimeError((root,proc.returncode,proc.stdout[-900:]))
        batch=load(raw)
    expected=[(s,t) for s in range(first,first+n) for t in ([-1] if mode=="train" else [0,1])]
    if [(r["seed"],r["team"]) for r in batch["rows"]]!=expected: raise ValueError("missing simulations")
    for row in batch["rows"]:
        assert row["bypass"]==0 and min(row["boards"])>0 and min(row["calls"])>0
        assert max(abs(a-b) for a,b in zip(row["charges"],row["fee_check"]))<1e-5
        assert row["kind"]==kind and row["ticks"]<=ticks
    if not out.exists(): raw.replace(out)
    return batch


def scenarios(first,n,mode,support=False):
    if n<4: raise ValueError("Use at least four seeds")
    names=["arena","relief","transit","deploy","maps"]
    if mode=="eval":
        # Final holdout uses disjoint seeds. Include two layout families not
        # seen in training and full economy games on untrained maps.
        counts=[n//5]*4+[n-4*(n//5)]
        ticks=[360,400,400,660,900]
        if support:
            names.append("support")
            counts=[n//6]*5+[n-5*(n//6)]
            ticks.append(400)
    elif support:
        names=["relief","transit","support"]
        counts=[n//4,n//4,n-2*(n//4)]
        ticks=[330,330,330]
    else:
        counts=[n//4]*3+[n-3*(n//4)]
        ticks=[300,330,330,500]
    jobs=[]
    for k,(kind,count,horizon) in enumerate(zip(names,counts,ticks)):
        # Keep all sections disjoint; change the layout order each epoch.
        chunk=2 if mode=="train" or kind in ("arena","relief","transit") else 1
        for i in range(0,count,chunk):
            jobs.append((kind,first+k*10000+i,min(chunk,count-i),horizon))
    return jobs


def rollout(project,out,model,first,n,mode,workers,support=False):
    jobs=scenarios(first,n,mode,support)
    with ThreadPoolExecutor(max_workers=workers) as pool:
        batches=list(pool.map(lambda job:worker(project,out,model,mode,job),jobs))
    rows=[row for data in batches for row in data["rows"]]
    samples=[row for data in batches for row in data["samples"]]
    assert len({r["seed"] for r in rows})==n
    save(out/"rows.json",rows)
    return rows,samples

def contrast(actor):
    # Compare routes for the SAME point. Prefer a detour only if the sampled
    # terrain advantage covers its cost. PPO still learns from actual capture.
    x=RNG.random((128,20))
    x[:,1]=0
    x[:,2]=(x[:,2]>.5)
    x[:,3:5]=1
    x[:,5:7]=0
    x[:,8]=0
    x[:,9]=.2+.7*x[:,9]
    x[:,11]=0
    x[:,15:]=0
    y=x.copy()
    y[:,16]=1
    y[:,17]=RNG.random(len(y))*.52
    y[:,18]=RNG.random(len(y))*.18
    gap=10*y[:,17]-3*y[:,18]-1.8
    logits=actor.forward(np.vstack((x,y))).ravel()
    d=np.clip(logits[len(x):]-logits[:len(x)]-gap,-1,1)
    actor.backward((np.r_[-d,d]*.19/len(d))[:,None])

def update(actor,critic,samples,regularizer=None):
    # Legacy deployment scorers supply five fields and have no external
    # reservations. Coordinated missions also record one offset per action.
    side,choices,pick,old,ret=zip(*(row[:5] for row in samples))
    bias=np.concatenate([row[5] if len(row)>5 else np.zeros(len(row[1])) for row in samples])
    offsets=np.r_[0,np.cumsum(list(map(len,choices)))]
    ids=np.repeat(np.arange(len(choices)),np.diff(offsets))
    x=np.vstack(choices)
    chosen=offsets[:-1]+np.asarray(pick)
    old,ret=np.asarray(old),np.asarray(ret)
    def probs():
        raw=actor.forward(x).ravel()+bias
        exp=np.exp(raw-np.maximum.reduceat(raw,offsets[:-1])[ids])
        return exp/np.bincount(ids,weights=exp)[ids]
    p=probs()
    drift=float(np.max(np.abs(np.log(p[chosen])-old)))
    if drift>3e-5: raise RuntimeError(f"Godot/Python mismatch {drift}")
    states=np.add.reduceat(x*p[:,None],offsets[:-1],axis=0)
    adv=ret-critic.forward(states).ravel()
    for t in [0,1]:
        m=np.asarray(side)==t
        adv[m]=(adv[m]-adv[m].mean())/max(.1,adv[m].std())
    for step in range(6):
        if step: p=probs()
        ratio=p[chosen]/np.exp(old)
        factor=adv*ratio*np.where(adv>0,ratio<1.2,ratio>.8)
        grad=p.copy()
        grad[chosen]-=1
        actor.backward((grad*factor[ids]/len(ret))[:,None])
        if regularizer: regularizer(actor)
        critic.backward((np.clip(critic.forward(states).ravel()-ret,-4,4)/len(ret))[:,None])
    return dict(decisions=np.bincount(side).tolist(),error=drift,biased=int(np.count_nonzero(bias)))

def compare(rows):
    if len(rows)%2: raise ValueError("one paired episode missing")
    for a,b in zip(rows[::2],rows[1::2]):
        assert [a["team"],b["team"]]==[0,1] and [a["seed"],a["map"],a["kind"],a["cash"]]==[b["seed"],b["map"],b["kind"],b["cash"]]
    report=dict(games=len(rows),seeds=len(rows)//2,bypass=sum(r["bypass"] for r in rows))
    for key in ("quality","scores","points","captures","conceded","point_seconds","defended","threatened","reinforcements","aid",
                "columns","arrivals","converted","via","orders","transit","stalled","inside","lingering","excess",
                "peak","charges","tk","losses","calls","boards","reviews","purchases"):
        v=np.array([[r[key][int(r["team"])^s] for s in range(2)] for r in rows])
        diff=(v[:,0]-v[:,1]).reshape(-1,2).mean(axis=1)
        delta=float(diff.mean())
        err=float(1.96*diff.std(ddof=1)/np.sqrt(len(diff))) if len(diff)>1 else 0.
        report[key]=dict(candidate=float(v[:,0].mean()),incumbent=float(v[:,1].mean()),
                         totals=v.sum(axis=0).tolist(),gain=delta,ci95=[delta-err,delta+err],
                         pairs=[int((diff>1e-8).sum()),int((diff< -1e-8).sum()),int((np.abs(diff)<=1e-8).sum())])
    return report


def summary(rows):
    stats=dict(games=len(rows),bypass=sum(r["bypass"] for r in rows))
    for k in ("calls","reviews","boards","via","orders","columns","captures","conceded","defended","threatened","reinforcements","aid","transit","stalled","charges","purchases"):
        stats[k]=sum(sum(r[k]) for r in rows)
    if "opportunities" in rows[0]: stats["opportunities"]=sum(sum(r["opportunities"]) for r in rows)
    stats["fee_error"]=max(abs(a-b) for r in rows for a,b in zip(r["charges"],r["fee_check"]))
    return stats


def run(args):
    p=args.project.resolve()
    root=args.out.resolve()
    root.mkdir(exist_ok=True,parents=True)
    active=load(p/"assets/validated_ai.json")
    assert active["schema"]=="combined1"
    initial=dict(schema="mission1",epoch=0,layers=active["mission"])
    save(root/"incumbent.json",initial)
    best=root/"best.json"
    history=[]
    offset=1000000 if args.support else 0
    train_seeds=set()
    if args.evaluate:
        best=root/"incumbent.json"
    elif not args.verify:
        actor=Scorer(args.rate)
        critic=Scorer(.006)
        for i,l in enumerate(initial["layers"]):
            actor.params[2*i][:]=np.asarray(l["w"]).reshape(actor.params[2*i].shape)
            actor.params[2*i+1][:]=l["b"]
        top=-np.inf
        current=root/"initial.json"
        save(current,actor.export(0))
        for epoch in range(1,args.epochs+1):
            start=time.monotonic()
            first=offset+85100000+(epoch-1)*113
            rows,samples=rollout(p,root/f"train{epoch:02d}",current,first,args.batch,"train",args.workers,args.support)
            assert not train_seeds.intersection(r["seed"] for r in rows)
            train_seeds.update(r["seed"] for r in rows)
            stats=update(actor,critic,samples)
            stats.update(epoch=epoch,data=summary(rows),seconds=round(time.monotonic()-start,2))
            current=root/f"epoch{epoch:02d}.json"
            save(current,actor.export(epoch))
            history.append(stats)
            save(root/"history.json",history)
            print("fit",epoch,stats,flush=True)
            if epoch%args.interval==0 or epoch==args.epochs:
                dev,_=rollout(p,root/f"dev{epoch:02d}",current,offset+85200000,args.dev,"dev",args.workers,args.support)
                assert not train_seeds.intersection(r["seed"] for r in dev)
                stats["dev"]=compare(dev)
                value=stats["dev"]["quality"]["gain"]
                if value>top:
                    top=value
                    save(best,actor.export(epoch))
                print("development",epoch,stats["dev"]["quality"],flush=True)
                save(root/"history.json",history)
        save(root/"selection.json",dict(epoch=load(best)["epoch"],dev_gain=top))
    if not best.exists(): raise FileNotFoundError(best)
    label="control" if args.evaluate else "test"
    if args.verify and args.evaluate and not (root/label/"rows.json").exists():
        rollout(p,root/label,best,offset+85300000,args.test,"eval",args.workers,args.support)
    replay=f"replay-{time.time_ns()}" if args.verify else label
    test,_=rollout(p,root/replay,best,offset+85300000,args.test,"eval",args.workers,args.support)
    assert not train_seeds.intersection(r["seed"] for r in test)
    if args.evaluate:
        for first,second in zip(test[::2],test[1::2]):
            if dict(first,team=0)!=dict(second,team=0): raise ValueError("identical policies changed the outcome")
    if args.verify:
        assert test==load(root/label/"rows.json")
    by_kind={kind:compare([r for r in test if r["kind"]==kind]) for kind in sorted({r["kind"] for r in test})}
    report=compare(test)
    report.update(epoch=load(best)["epoch"],by_kind=by_kind)
    report["max_error"]=max((r["error"] for r in history),default=0.)
    report["passed"]=bool(report["quality"]["ci95"][0]>0 and report["scores"]["gain"]>=0
                          and report["lingering"]["gain"]<=0 and report["captures"]["gain"]>=0)
    save(root/("verify.json" if args.verify else label+"_report.json"),report)
    for k in ("quality","scores","captures","defended","charges","lingering"):print(k,report[k])


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--project",type=Path,default=ROOT/"godot")
    p.add_argument("--out",type=Path,default=HERE/"active")
    p.add_argument("--verify",action="store_true",help="fresh deterministic replay of a completed run")
    p.add_argument("--evaluate",action="store_true",help="candidate and incumbent both use the active mission")
    p.add_argument("--support",action="store_true",help="extra contested starts with independent train, development and test seeds")
    p.add_argument("--rate",type=float,default=.00115)
    for k,v in dict(epochs=8,batch=24,workers=2,dev=12,test=60,interval=2).items():p.add_argument("--"+k,type=int,default=v)
    args=p.parse_args()
    if not (1<=args.workers and 4<=args.batch<=100 and (6 if args.support else 5)<=args.test<=5000 and 4<=args.dev<=5000 and 1<=args.epochs<=80 and args.interval>0):
        p.error("workers, intervals and disjoint split sizes are outside bounds")
    run(args)
