"""Two-sided group PPO in parallel headless Godot matches."""
import os,sys,json,argparse,subprocess,time
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
os.environ["OPENBLAS_NUM_THREADS"]="1"
HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[1]
sys.path.insert(0,str(HERE.parent/"neural"))
from train import Network,save,ENGINE,np,RNG
LIVE=ROOT/"godot/assets/command.json"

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

def worker(i,first,n,path,mode):
    out=HERE/f"batch{i}.json"
    env=dict(os.environ,APPDATA=str(HERE/f"profile{i}"))
    Path(env["APPDATA"]).mkdir(exist_ok=True)
    cmd=[str(ENGINE),"--headless","--path",str(ROOT/"godot"),"--log-file",str(HERE/f"worker{i}.log"),
         "--script","tests/selfplay.gd","--quit-after","2","--",path.as_posix(),out.as_posix(),str(first),str(n),mode]
    res=subprocess.run(cmd,env=env,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=300,
                       creationflags=getattr(subprocess,"CREATE_NO_WINDOW",0))
    if res.returncode or b"ERROR:" in res.stdout: raise RuntimeError(res.stdout[:1200].decode(errors="replace"))
    batch=json.loads(out.read_text())
    expected=[(s,t) for s in range(first,first+n) for t in ([-1] if mode=="train" else [0,1])]
    if [(r["seed"],r["team"]) for r in batch["rows"]]!=expected: raise ValueError("missing simulations")
    if mode=="train" and any(min(r["calls"])<1 for r in batch["rows"]): raise ValueError("one-sided match")
    return batch

def rollout(path,start,n,mode):
    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        jobs=[pool.submit(worker,i,int(p[0]),len(p),path,mode) for i,p in enumerate(np.array_split(np.arange(start,start+n),min(n,args.workers)))]
        batches=[j.result() for j in jobs]
    return [r for b in batches for r in b["rows"]],[r for b in batches for r in b["samples"]]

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
    side,choices,pick,old,ret=zip(*samples)
    offsets=np.r_[0,np.cumsum(list(map(len,choices)))]
    ids=np.repeat(np.arange(len(choices)),np.diff(offsets))
    x=np.vstack(choices)
    chosen=offsets[:-1]+np.asarray(pick)
    old,ret=np.asarray(old),np.asarray(ret)
    def probs():
        raw=actor.forward(x).ravel()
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
    return dict(decisions=np.bincount(side).tolist(),error=drift)

def compare(rows):
    def diff(r):
        t=r["team"]
        return r["scores"][t]-r["scores"][1-t]
    stats={}
    for k in ["scores","points","captures","point_seconds","columns","arrivals","converted"]:
        stats[k]=[float(np.mean([r[k][r["team"]^s] for r in rows])) for s in [0,1]]
    ds=np.array(list(map(diff,rows)))
    stats.update(games=len(rows),wins=int((ds>0).sum()),draws=int((ds==0).sum()),margin=float(ds.mean()))
    return stats

def run():
    best=HERE/"best.json"
    if args.verify or args.evaluate: best=LIVE
    else:
        actor=Scorer(.009)
        critic=Scorer(.01)
        if args.first:
            for _ in range(230): prior(actor)
        else:
            initial=json.loads((HERE/"second_best.json").read_text())
            for i,l in enumerate(initial["layers"]):
                actor.params[2*i][:]=np.asarray(l["w"]).reshape(actor.params[2*i].shape)
                actor.params[2*i+1][:]=l["b"]
            actor.lr=.003
            for _ in range(32): contrast(actor)
        actor.lr=.002 if not args.first else .0035
        history=[]
        top=-np.inf
        current=HERE/"latest.json"
        save(current,actor.export(0))
        for epoch in range(1,args.epochs+1):
            t=time.monotonic()
            rows,samples=rollout(current,700000+(epoch-1)*args.batch,args.batch,"train")
            stats=update(actor,critic,samples,None if args.first else contrast)
            stats.update(epoch=epoch,episodes=epoch*args.batch,columns=sum(sum(r["columns"]) for r in rows))
            save(current,actor.export(epoch))
            if epoch%4==0 or epoch==args.epochs:
                dev,_=rollout(current,800000,args.dev,"dev")
                stats["dev"]=compare(dev)
                if stats["dev"]["margin"]>top and (args.first or stats["dev"]["converted"][0]>0):
                    top=stats["dev"]["margin"]
                    save(best,actor.export(epoch))
            stats["seconds"]=round(time.monotonic()-t,2)
            history.append(stats)
            save(HERE/"progress.json",history)
            print(epoch,stats["decisions"],"columns",stats["columns"],"dev",stats.get("dev",{}).get("margin","-"),stats["seconds"],flush=True)
        if not np.isfinite(top): raise ValueError("No qualifying checkpoint")
    rows,_=rollout(best,910000,args.test,"eval")
    report=compare(rows)
    report["maps"]={str(i):compare([r for r in rows if r["map"]==i]) for i in range(8) if any(r["map"]==i for r in rows)}
    report["epoch"]=json.loads(best.read_text())["epoch"]
    baseline=HERE/("balance_rows.json" if args.evaluate else "paired.json")
    if args.verify:
        if rows!=json.loads(baseline.read_text()): raise ValueError("replay differs")
        print("Exact replay",len(rows))
    elif args.evaluate:
        save(baseline,rows)
    else:
        report.update(workers=args.workers,episodes=args.batch*args.epochs,dev_seeds=args.dev,
            samples=np.sum([r["decisions"] for r in history],axis=0).tolist(),max_drift=max(r["error"] for r in history))
        save(baseline,rows)
    name=("balance_" if args.evaluate else "")+("verify.json" if args.verify else "report.json")
    save(HERE/name,report)
    print("epoch",report["epoch"],"mean scores",report["scores"],"wins",report["wins"],"draws",report["draws"])

if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("--first",action="store_true")
    p.add_argument("--verify",action="store_true")
    p.add_argument("--evaluate",action="store_true",help="Evaluate live weights under current balance separately from training results. Combine with --verify to replay.")
    for k,v in dict(epochs=12,batch=60,workers=12,dev=36,test=80).items(): p.add_argument("--"+k,type=int,default=v)
    args=p.parse_args()
    run()
