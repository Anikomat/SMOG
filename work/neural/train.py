"""On-policy clipped actor critic. The simulator samples the deployed GDScript policy."""
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import json, argparse, os, subprocess
os.environ["OPENBLAS_NUM_THREADS"]="1"
import numpy as np

HERE=Path(__file__).parent.resolve()
ROOT=HERE.parents[1]
ENGINE=ROOT/"work/engine/Godot_v4.5.1-stable_win64_console.exe"
NAMES=["infantry","mechanized","armor","recon","artillery","logistics","group"]
RNG=np.random.default_rng(4071)

def save(file, obj):
    p=Path(file)
    t=p.with_suffix(".tmp")
    t.write_text(json.dumps(obj,allow_nan=False,indent=1),encoding="utf8")
    t.replace(p)

class Network:
    def __init__(self,lr):
        self.params=[]
        self.lr=lr
        self.step=0
        for a,b in [(20,24),(24,16),(16,7)]:
            self.params.extend([RNG.normal(size=(b,a))*np.sqrt(2/(a+b))*(.18 if b==7 else 1),np.zeros(b)])
        self.m=[np.zeros_like(x) for x in self.params]
        self.v=[np.zeros_like(x) for x in self.params]
    def model(self,epoch):
        return dict(schema=2,epoch=epoch,heads=NAMES,layers=[dict(w=w.flatten().tolist(),b=b.tolist())
            for w,b in zip(self.params[::2],self.params[1::2])])
    def forward(self,x):
        self.activations=[x]
        for i in [0,2,4]:
            x=x@self.params[i].T+self.params[i+1]
            if i!=4: x=np.tanh(x)
            self.activations.append(x)
        return x
    def backward(self,d):
        grads=[]
        for i in [4,2,0]:
            prev=self.activations[i//2]
            grads[:0]=[d.T@prev,d.sum(axis=0)]
            if i: d=(d@self.params[i])*(1-prev**2)
        norm=max(1,np.sqrt(sum((g*g).sum() for g in grads))/.6)
        self.step+=1
        for p,m,v,g in zip(self.params,self.m,self.v,grads):
            g=g/norm
            m*=.9
            m+=.1*g
            v*=.999
            v+=.001*g*g
            p-=self.lr*(m/(1-.9**self.step))/(np.sqrt(v/(1-.999**self.step))+1e-7)

def worker(idx,model,first,count,mode):
    output=HERE/f"batch{idx}.json"
    env=dict(os.environ, APPDATA=str(HERE/f"profile{idx}"))
    Path(env["APPDATA"]).mkdir(exist_ok=True)
    cmd=[str(ENGINE),"--headless","--path",str(ROOT/"godot"),"--log-file",str(HERE/f"worker{idx}.log"),
         "--script","tests/neural_arena.gd","--quit-after","2","--",model.as_posix(),output.as_posix(),str(first),str(count),mode]
    res=subprocess.run(cmd,env=env,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,
        creationflags=getattr(subprocess,"CREATE_NO_WINDOW",0),timeout=180)
    if res.returncode or b"ERROR:" in res.stdout:
        raise RuntimeError(res.stdout[:1800].decode(errors="replace"))
    out=json.loads(output.read_text())
    policies=["rules","linear","net"] if mode=="eval" else ["net"]
    if [(r["seed"],r["policy"]) for r in out["rows"]]!=[(s,p) for s in range(first,first+count) for p in policies]:
        raise ValueError("Incomplete or mismatched rollout")
    return out

def roll(model,first,n,mode,workers):
    parts=np.array_split(np.arange(first,first+n),min(workers,n))
    with ThreadPoolExecutor(max_workers=workers) as pool:
        jobs=[pool.submit(worker,i,model,int(part[0]),len(part),mode) for i,part in enumerate(parts)]
        batches=[j.result() for j in jobs]
    return ([r for b in batches for r in b["rows"]],[s for b in batches for s in b["data"]])

def mean(rows):
    keys=["score","front","cost","casualties","returns","ammo","repair","assists","shell","calls"]
    result={k:float(np.mean([r[k] for r in rows])) for k in keys}
    result["roles"]=np.mean([r["roles"] for r in rows],axis=0).tolist()
    return result

def contrasts(n):
    # Matched examples: same surroundings, different damage or remaining stock.
    # These priors are used only in training. Real actions are sampled by Godot.
    head=np.repeat(np.arange(7),n)
    x=np.zeros((len(head),20))
    x[:,:8]=RNG.uniform(size=(len(head),8))
    x[:,3]*=.3
    x[:,7]=0
    x[:,8:12]=[.75,.85,.4,.78]
    x[:,12]=RNG.random(len(head))*.75
    x[:,13]=RNG.integers(0,2,len(head))
    x[head==5,10]=1.
    x[head==5,14]=.55
    x[:,17:20]=[.07,.22,1.]
    y=x.copy()
    y[:,8:12]=[.31,.5,.4,.35]
    y[:,17]=.34
    stock=RNG.random(len(head))<.35
    y[stock]=x[stock]
    y[stock,10]=.045
    y[stock,11]=.42
    # A truck has no firing slots. Its ammo feature always stays full,
    # and it must return to a gate rather than another truck.
    y[head==5,10]=1.
    x[head==5,13]=0.
    y[head==5,13]=0.
    y[stock & (head==5),14]=.035
    x[head==6,8:]=0
    y[head==6,8:]=0
    x[head==6,6]=0
    y[head==6,6]=1.
    # An idle group with reachable repair capacity can afford to refit
    # partially disabled squads before moving out.
    rest=x.copy()
    rest[:,7]=1
    rest[:,5]=0
    rest[:,12]=.18
    rest[:,13]=1
    rest[head==5,13]=0
    rest[head==6,8:]=0
    return np.vstack([x,y,rest]),np.tile(head,3),np.repeat([.08,.92,.9],len(head))

def prior_step(actor,scale):
    x,h,target=contrasts(32)
    out=actor.forward(x)
    index=np.arange(len(h)),h
    grad=np.zeros_like(out)
    grad[index]=(1/(1+np.exp(-out[index]))-target)*scale/len(h)
    actor.backward(grad)

def probes(actor):
    x,h,_=contrasts(64)
    p=1/(1+np.exp(-actor.forward(x)[np.arange(len(h)),h]))
    return p.reshape(3,7,-1).mean(axis=2).T.tolist()

def improve(actor,critic,data):
    x,head,act,old,ret=map(np.asarray,zip(*data))
    ids=np.arange(len(data))
    counts=np.bincount(head,minlength=7)
    prob=1/(1+np.exp(-actor.forward(x)[ids,head]))
    diff=float(np.max(np.abs(prob-old)))
    if diff>1e-5: raise RuntimeError(f"inference drift {diff}")
    adv=ret-critic.forward(x)[ids,head]
    # Equalize active heads while damping the smallest batches.
    for h,n in enumerate(counts):
        if n:
            mask=head==h
            y=adv[mask]
            adv[mask]=(y-y.mean())/max(.25,y.std())
    weight=1/np.maximum(counts[head],12)
    weight/=weight.sum()
    for epoch in range(6):
        logits=actor.forward(x)[ids,head]
        p=1/(1+np.exp(-logits))
        ratio=np.where(act,p/old,(1-p)/(1-old))
        valid=np.where(adv>=0,ratio<1.2,ratio>.8)
        grad=np.zeros((len(ids),7))
        grad[ids,head]=weight*(-valid.astype(float)*adv*ratio*(act-p)+.008*logits*p*(1-p))
        actor.backward(grad)
        prior_step(actor,.35)
        grad[ids,head]=weight*np.clip(critic.forward(x)[ids,head]-ret,-3,3)
        critic.backward(grad)
    return counts,diff

def train(args):
    actor=Network(.003)
    critic=Network(.009)
    initial=actor.params[4].copy()
    total=np.zeros(7,dtype=int)
    metrics=[]
    best=-np.inf
    champion=HERE/"best.json"
    if args.verify:
        champion=ROOT/"godot/assets/rotation_net.json"
    else:
        for _ in range(150): prior_step(actor,1.)
        initial=actor.params[4].copy()
        for epoch in range(1,args.epochs+1):
            current=HERE/"rollout.json"
            save(current,actor.model(epoch-1))
            rows,data=roll(current,54000+(epoch-1)*args.batch,args.batch,"train",args.workers)
            counts,delta=improve(actor,critic,data)
            total+=counts
            save(HERE/"latest.json",actor.model(epoch))
            drift=np.linalg.norm(actor.params[4]-initial,axis=1)
            stats=dict(epoch=epoch,head_samples=counts.tolist(),head_change=drift.tolist(),inference_error=delta,train=mean(rows))
            if epoch%4==0 or epoch==args.epochs:
                dev,_=roll(HERE/"latest.json",64000,32,"dev",args.workers)
                stats["dev"]=mean(dev)
                stats["probes"]=probes(actor)
                if all(a<.5<min(b,c) for a,b,c in stats["probes"]) and stats["dev"]["score"]>best:
                    best=stats["dev"]["score"]
                    save(champion,actor.model(epoch))
            metrics.append(stats)
            save(HERE/"progress.json",metrics)
            print("epoch",epoch,"decisions",len(data),"heads",counts,"score",round(stats["train"]["score"],3),"dev",stats.get("dev",{}).get("score","-"),flush=True)
        if not np.all(total>0) or not np.all(drift>0): raise RuntimeError("Unused head")
        if not np.isfinite(best): raise RuntimeError("No responsive checkpoint")
    rows,_=roll(champion,97000,args.test,"eval",args.workers)
    by={k:[r for r in rows if r["policy"]==k] for k in ["rules","linear","net"]}
    result={k:mean(v) for k,v in by.items()}
    result["paired_higher"]={k:sum(x["score"]>y["score"] for x,y in zip(by["net"],by[k])) for k in ["rules","linear"]}
    result.update(test=args.test,seed=97000,epoch=json.loads(champion.read_text())["epoch"])
    result["groups"]={}
    for label,rest in [("rest_first",True),("immediate",False)]:
        group={k:[r for r in v if (r["seed"]%4==0)==rest] for k,v in by.items()}
        if group["net"]:
            result["groups"][label]={"seeds":len(group["net"]),**{k:mean(v) for k,v in group.items()}}
    if not args.verify:
        chosen=metrics[result["epoch"]-1]
        result.update(epochs=args.epochs,training_episodes=args.epochs*args.batch,head_samples=total.tolist(),heads=NAMES,
                      probes=chosen["probes"],head_change=chosen["head_change"],
                      max_inference_error=max(m["inference_error"] for m in metrics))
    save(HERE/("verify.json" if args.verify else "report.json"),result)
    save(HERE/("verify_rows.json" if args.verify else "paired.json"),rows)
    if args.verify and (HERE/"paired.json").is_file():
        reference=json.loads((HERE/"paired.json").read_text())
        if len(rows)==len(reference) and reference[0]["seed"]==rows[0]["seed"]:
            if rows!=reference: raise RuntimeError("Installed model did not reproduce paired evaluation")
            print("Exact replay of",len(rows),"rollouts")
    print({k:result[k]["score"] for k in by},flush=True)

if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("--epochs",type=int,default=24)
    parser.add_argument("--batch",type=int,default=48)
    parser.add_argument("--workers",type=int,default=4)
    parser.add_argument("--test",type=int,default=64)
    parser.add_argument("--verify",action="store_true")
    train(parser.parse_args())
