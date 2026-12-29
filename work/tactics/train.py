"""On-policy Godot rollouts, separate squad and group policies."""
from pathlib import Path
import os, sys, json, subprocess, argparse
os.environ["OPENBLAS_NUM_THREADS"]="1"
from concurrent.futures import ThreadPoolExecutor
HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[1]
sys.path.insert(0,str(HERE.parent/"neural"))
from train import Network, save, ENGINE, RNG, np
LIVE=ROOT/"godot/assets/tactics.json"
BRANCHES=[[3,3,3,2],[3,4]]

class Actor(Network):
    def __init__(self,level,lr):
        self.params=[]
        self.step=0
        self.lr=lr
        for a,b in [(20,16),(16,12),(12,11)]:
            self.params.extend([RNG.normal(size=(b,a))*np.sqrt(2/(a+b))*(.25 if b==11 else 1),np.zeros(b)])
        if not level: self.params[-1][9]=.55
        self.m=[np.zeros_like(x) for x in self.params]
        self.v=[np.zeros_like(x) for x in self.params]
    def export(self):
        return self.model(0)["layers"]

def worker(i,first,n,model,mode):
    output=HERE/f"batch{i}.json"
    env=dict(os.environ, APPDATA=str(HERE/f"profile{i}"))
    Path(env["APPDATA"]).mkdir(exist_ok=True)
    cmd=[str(ENGINE),"--headless","--path",str(ROOT/"godot"),"--log-file",str(HERE/f"worker{i}.log"),
         "--script","tests/tactics_arena.gd","--quit-after","2","--",model.as_posix(),output.as_posix(),str(first),str(n),mode]
    res=subprocess.run(cmd,env=env,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,
        creationflags=getattr(subprocess,"CREATE_NO_WINDOW",0),timeout=getattr(args,"timeout",180))
    if res.returncode or b"ERROR:" in res.stdout:
        raise RuntimeError(res.stdout[:2200].decode(errors="replace"))
    out=json.loads(output.read_text())
    if len(out['rows'])!=n*(2 if mode=="eval" else 1): raise ValueError("missing episodes")
    return out

def roll(model,first,n,mode):
    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        jobs=[pool.submit(worker,i,int(p[0]),len(p),model,mode)
              for i,p in enumerate(np.array_split(np.arange(first,first+n),min(args.workers,n)))]
        batches=[j.result() for j in jobs]
    return ([r for b in batches for r in b["rows"]],[s for b in batches for s in b["data"]])

def prior(level,actor,strength):
    # Examples keep rarely observed orders and low-ammo behavior represented.
    n=192
    x=RNG.random((n,20))
    ids=np.arange(n)
    if level==0:
        k=ids%6
        x[:,:6]=np.eye(6)[k]
        x[:,11:18]=(x[:,11:18]>.5)
        x[:,12]=1-x[:,11]
        pressure=(x[:,13]>0)&(x[:,14]>0)
        pace=np.where(pressure & (k==0),2,np.where(pressure & (k>=2) & (k!=3),1,0))
        spread=np.where((k==0)|(x[:,16]>0),1,np.where((k==3)&(x[:,11]>0),2,0))
        aim=np.where((k==1)|(k==2),2,np.where((k==4)|(x[:,8]<.25),1,0))
        pause=((x[:,8]<.14)&(x[:,18]>.64)&(x[:,13]==0)).astype(int)
        target=[pace,spread,aim,pause]
    else:
        x[:,:6]/=x[:,:6].sum(axis=1,keepdims=True)
        x[:,8]=(x[:,8]>.8)
        x[:,12]=x[:,12]*2-1
        # Include fresh groups with equally strong flanks and asymmetric cover.
        x[:96,:6]=[.25,.25,.125,.125,.125,.125]
        x[:96,6]=.6+.4*x[:96,6]
        x[:96,7:9]=0
        x[:96,10:12]=[.266,0.]
        x[:96,13:]=[0,.3,.3,.5,0,0,0]
        x[:,13]=(x[:,13]>.6)
        x[:,17:]=(x[:,17:]>.55)
        target_id=np.where((x[:,8]>0)|(x[:,14]+.35<x[:,15]),0,np.where((x[:,11]>.55)&(x[:,6]>.6),2,1))
        line=np.where((x[:,9]>.45)&(x[:,7]<.5)&(x[:,6]>.52),2+(x[:,12]>0),np.where((x[:,6]<.4)|(x[:,9]>.65),0,1))
        target=[target_id,line]
    logits=actor.forward(x)
    grad=np.zeros_like(logits)
    p=0
    for label,w in zip(target,BRANCHES[level]):
        prob=np.exp(logits[:,p:p+w])
        grad[:,p:p+w]=prob/prob.sum(axis=1,keepdims=True)
        grad[ids,p+label]-=1
        p+=w
    actor.backward(grad*strength/n)

def update(level,actor,critic,samples):
    h,x,actions,old,ret=zip(*(r for r in samples if (r[0]==6)==level))
    h,x,old,ret=map(np.asarray,(h,x,old,ret))
    idx=np.arange(len(h))
    counts=np.bincount(h,minlength=7)
    adv=ret-critic.forward(x)[idx,h]
    for k in np.unique(h):
        mask=h==k
        adv[mask]=(adv[mask]-adv[mask].mean())/max(.2,adv[mask].std())
    weights=1/counts[h]
    weights/=weights.sum()
    for step in range(5):
        logits=actor.forward(x)
        logp=np.zeros(len(h))
        grad=np.zeros_like(logits)
        start=0
        for j,width in enumerate(BRANCHES[level]):
            chosen=np.array([a[j] if j<len(a) else -1 for a in actions])
            ids=idx[chosen>=0]
            p=logits[ids,start:start+width]
            p=np.exp(p-p.max(axis=1,keepdims=True))
            p/=p.sum(axis=1,keepdims=True)
            logp[ids]+=np.log(p[np.arange(len(ids)),chosen[ids]])
            grad[ids,start:start+width]=-p
            grad[ids,start+chosen[ids]]+=1
            start+=width
        if step==0:
            drift=float(np.max(np.abs(logp-old)))
            if drift>2e-5: raise ValueError(f"Godot prediction error {drift}")
        ratio=np.exp(logp-old)
        grad*=(-weights*adv*ratio*np.where(adv>0,ratio<1.2,ratio>.8))[:,None]
        actor.backward(grad)
        prior(level,actor,1.2 if level else .14)
        dv=np.zeros_like(grad)
        dv[idx,h]=weights*np.clip(critic.forward(x)[idx,h]-ret,-4,4)
        critic.backward(dv)
    return counts,drift

def stats(rows):
    return {k:np.mean([r[k] for r in rows],axis=0).tolist() for k in
            ("score","casualties","points","damage","spent","roles","supply","assists")}

def run():
    best=HERE/"best.json"
    if args.verify: best=LIVE
    else:
        actors=[Actor(i,.004) for i in range(2)]
        critics=[Actor(i,.009) for i in range(2)]
        def model(ep):
            return dict(schema="tactics1",epoch=ep,squad=actors[0].export(),command=actors[1].export())
        for i,actor in enumerate(actors):
            actor.lr=.009
            for _ in range(235): prior(i,actor,1.)
            actor.lr=.0025
        current=HERE/"latest.json"
        save(current,model(0))
        top=-np.inf
        history=[]
        total=np.zeros(7,dtype=int)
        for epoch in range(1,args.epochs+1):
            rows,data=roll(current,550000+(epoch-1)*args.batch,args.batch,"train")
            c,d=zip(*(update(i,actors[i],critics[i],data) for i in range(2)))
            total+=sum(c)
            save(current,model(epoch))
            record=dict(epoch=epoch,samples=sum(c).tolist(),drift=max(d),train=stats(rows))
            if epoch%3==0 or epoch==args.epochs:
                dev,_=roll(current,575000,36,"dev")
                record["dev"]=stats(dev)
                record["orders"]=sorted(set(order[1] for row in dev for order in row["orders"]))
                if any(o>=2 for o in record["orders"]) and record["dev"]["score"]>top:
                    top=record["dev"]["score"]
                    save(best,model(epoch))
            history.append(record)
            save(HERE/"progress.json",history)
            print(epoch,record["samples"],round(record["train"]["score"],2),record.get("dev",{}).get("score",""),flush=True)
        if not np.isfinite(top): raise ValueError("no column decisions on dev maps")
        if not np.all(total>0): raise ValueError("missing role")
    rows,_=roll(best,590000,args.test,"eval")
    report={"epoch":json.loads(best.read_text())["epoch"],"pairs":args.test}
    if not args.verify:
        report.update(samples=total.tolist(),episodes=args.epochs*args.batch,max_drift=max(r["drift"] for r in history))
    for key in ["fixed","net"]:
        group=[r for r in rows if r["policy"]==key]
        report[key]=stats(group)
        report[key]["maps"]=[stats([r for r in group if r["map"]==m]) for m in range(8)]
    report["higher"]=sum(y["score"]>x["score"] for x,y in zip(rows[::2],rows[1::2]))
    if args.verify:
        if rows!=json.loads((HERE/"paired.json").read_text()): raise ValueError("results changed")
        print("Exact replay",len(rows))
    else: save(HERE/"paired.json",rows)
    save(HERE/("verify.json" if args.verify else "report.json"),report)
    print(report["epoch"],report["fixed"]["score"],report["net"]["score"],report["higher"])

if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("--verify",action="store_true")
    for key,value in dict(workers=4,epochs=24,batch=48,test=80).items(): p.add_argument("--"+key,type=int,default=value)
    args=p.parse_args()
    run()
