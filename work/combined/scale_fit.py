"""Joint on-policy training in a private, frozen copy of the live project."""
import os, sys, json, time, argparse, subprocess
import copy
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
os.environ["OPENBLAS_NUM_THREADS"]=os.environ["OMP_NUM_THREADS"]="1"
HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[1]
sys.path.insert(0,str(HERE.parent/"selfplay"))
from train_command import Scorer, Network, save, ENGINE, np

NAMES=("dispatch","mix","mission","formation","economy")
SIGMA=.22
TEMP=.72
def load(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))

def jobs(first,count,mode,ticks,field="arena",legacy=False):
    result=[]
    for i in range(count):
        seed=first+i
        # Stratify budgets, map layout, income and kit type independently.
        cash=[1200,1560,2160,2880,3960,5400][(i*5+seed//8)%6]
        rate=[.75,1.,1.5,2.][(seed//6+i)%4]
        old=(i%4==seed//4%4) if mode=="train" else legacy
        terrain=field if field=="arena" else ("plains","basin","west","lake")[i%4]
        if field=="mixed":
            terrain=("arena","arena","central","twin")[(seed//8+i)%4]
        for side in ([-1] if mode=="train" else [0,1]):
            result.append(dict(seed=seed,cash=cash,rate=rate,side=side,map=terrain,legacy=old,ticks=ticks))
    return result

def generate(folder,label,model,scenarios,*,project=None,shard_size=2,serial=False,workers=None):
    root=folder/label
    root.mkdir(parents=True,exist_ok=True)
    # Keep shards fixed regardless of the number of simulation processes.
    shards=[scenarios[i:i+shard_size] for i in range(0,len(scenarios),shard_size)]
    def worker(i):
        run=root/f"{i:03d}"
        run.mkdir(exist_ok=True)
        source=run/"jobs.json"
        output=run/"out.json"
        config=run/"policy.json"
        if output.exists():
            assert load(source)==shards[i] and load(config)==model
            data=load(output)
        else:
            save(source,shards[i])
            save(config,model)
            raw=run/"pending.json"
            cmd=[str(ENGINE),"--headless","--path",str(project or folder.parent/"project"),
                 "--log-file",str(run/"engine.log"),"--quit-after","2","--script",str(HERE/"deploy.gd"),
                 "--",config.as_posix(),source.as_posix(),raw.as_posix()]
            if serial: cmd.append("--sim-serial")
            proc=subprocess.run(cmd,cwd=ROOT,env=dict(os.environ,APPDATA=str(run)),stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT,timeout=1200,creationflags=getattr(subprocess,"CREATE_NO_WINDOW",0))
            (run/"process.log").write_bytes(proc.stdout)
            if proc.returncode or b"ERROR:" in proc.stdout or b"FAIL " in proc.stdout:
                raise RuntimeError((run,proc.returncode,proc.stdout[-700:]))
            data=load(raw)
        assert len(data["rows"])==len(shards[i])
        for job,row in zip(shards[i],data["rows"]):
            assert row["seed"]==job["seed"] and job["side"]==row["team"]
            if "decks" in job: assert row["native"] and row["map"]==job["map"]
            assert row["time"]==job["ticks"] or row["winner"]>=0
            for s in row["sides"]:
                assert s["ledger"]<.01 and s["calls"][4]>0 and s["cash"]>=0
                assert s["calls"][3 if job["legacy"] else 1]==0
        if not output.exists(): raw.replace(output)
        return data
    results=[]
    start=time.monotonic()
    while len(results)<len(shards):
        width=workers or int((folder.parent/"workers.txt").read_text(encoding="utf-8-sig").strip())
        assert 1<=width<=16
        with ThreadPoolExecutor(max_workers=width) as pool:
            results.extend(pool.map(worker,range(len(results),min(len(shards),len(results)+width))))
        print(label,len(results),"/",len(shards),"shards",round(time.monotonic()-start,1),"s",flush=True)
    rows=[r for data in results for r in data["rows"]]
    samples=[[r for d in results for r in d["samples"][i]] for i in range(5)]
    save(root/"rows.json",rows)
    return rows,samples


def net(lr,shape,rng):
    model=Network(lr)
    model.params=[]
    for m,n in zip(shape,shape[1:]):
        model.params.extend([rng.normal(size=(n,m))*np.sqrt(2/(n+m)),np.zeros(n)])
    model.m=[np.zeros_like(x) for x in model.params]
    model.v=[np.zeros_like(x) for x in model.params]
    return model


class Linear:
    def __init__(self,lr,values):
        self.lr=lr
        self.params=[np.array(values).reshape(18,18)]
        self.m=np.zeros_like(self.params[0])
        self.v=np.zeros_like(self.params[0])
        self.t=0
    def forward(self,x):
        self.x=x
        return x@self.params[0].T
    def backward(self,dy):
        g=dy.T@self.x
        self.t+=1
        self.m=.9*self.m+.1*g
        self.v=.999*self.v+.001*g*g
        self.params[0]-=self.lr*(self.m/(1-.9**self.t))/(np.sqrt(self.v/(1-.999**self.t))+1e-7)


class Head:
    def __init__(self,i,cfg,lr):
        self.i=i
        key=NAMES[i]
        rng=np.random.default_rng(813221+i)
        if i<3:
            self.actor=Scorer(lr)
            for k,l in enumerate(cfg[key]):
                self.actor.params[2*k][:]=np.asarray(l["w"]).reshape(self.actor.params[2*k].shape)
                self.actor.params[2*k+1][:]=l["b"]
        elif i==3:
            self.actor=Linear(lr,cfg[key]["weights"])
        else:
            shape=cfg[key]["shape"]
            self.actor=net(lr,shape,rng)
            offset=0
            for k,(m,n) in enumerate(zip(shape,shape[1:])):
                stop=offset+(m+1)*n
                layer=np.asarray(cfg[key]["weights"][offset:stop]).reshape(n,m+1)
                self.actor.params[2*k][:]=layer[:,:-1]
                self.actor.params[2*k+1][:]=layer[:,-1]
                offset=stop
        self.start=copy.deepcopy(self.actor.params)
        self.critic=net(.005,[(20,20,20,18,24)[i],16,12,1],rng)

    def export(self,cfg):
        key=NAMES[self.i]
        if self.i<3:
            cfg[key]=self.actor.model(0)["layers"]
        else:
            weights=self.actor.params
            if self.i==3:
                values=weights[0].ravel()
            else:
                values=np.concatenate([np.c_[w,b].ravel() for w,b in zip(weights[::2],weights[1::2])])
            assert np.max(np.abs(values))<8
            cfg[key]["weights"]=values.tolist()
            cfg[key]["label"]="scale-joint"

    def fit(self,samples):
        side=np.array([s[0] for s in samples])
        returns=np.array([s[4] for s in samples])
        n=len(samples)
        rows=np.arange(n)
        x=np.vstack([s[1] for s in samples])
        policy=self.actor
        critic=self.critic
        biased=0
        if self.i==4:
            # The stochastic action is the pre-tanh spending plan. Charging
            # noise in this space keeps the likelihood ratio well-defined
            # even at hard spending caps and for rounded procurement quotes.
            noise=np.array([s[2] for s in samples])
            old_output=np.array([s[3] for s in samples])
            action=policy.forward(x)+noise
            drift=float(np.max(abs(np.tanh(action)-old_output)))
            state=x
            def evaluate():
                residual=action-policy.forward(x)
                ratio=np.exp(np.clip((noise**2-residual**2).sum(axis=1)/(2*SIGMA**2),-15,15))
                return ratio,lambda factor:-residual*factor[:,None]/(SIGMA**2*n)
        else:
            picks=np.asarray([s[2] for s in samples],dtype=int)
            old=np.array([s[3] for s in samples])
            if self.i==3:
                legal=[s[5] for s in samples]
                acts=np.concatenate(legal).astype(int)
                bias=np.concatenate([s[6] for s in samples])/TEMP
            else:
                legal=[s[1] for s in samples]
                # External reservation and frontage scores are observations,
                # never fitted parameters. Add them in *every* PPO pass.
                bias=np.concatenate([s[5] if len(s)>5 and s[5] else np.zeros(len(s[1])) for s in samples])
                biased=int(np.count_nonzero(bias))
            counts=list(map(len,legal))
            offsets=np.r_[0,np.cumsum(counts)]
            ids=np.repeat(rows,counts)
            chosen=offsets[:-1]+picks
            def probability():
                scores=policy.forward(x)
                logits=(scores[ids,acts]/TEMP if self.i==3 else scores.ravel())+bias
                exp=np.exp(logits-np.maximum.reduceat(logits,offsets[:-1])[ids])
                return exp/np.bincount(ids,weights=exp)[ids]
            p=probability()
            drift=float(np.max(abs(np.log(p[chosen])-old)))
            state=x if self.i==3 else np.add.reduceat(x*p[:,None],offsets[:-1],axis=0)
            def evaluate():
                p=probability()
                ratio=p[chosen]/np.exp(old)
                def gradient(factor):
                    g=p.copy()
                    g[chosen]-=1.
                    g*=factor[ids]/n
                    if self.i<3: return g[:,None]
                    out=np.zeros((n,18))
                    out[ids,acts]=g/TEMP
                    return out
                return ratio,gradient
        if not np.isfinite(drift) or drift>3e-5: raise ValueError((NAMES[self.i],drift))
        adv=returns-critic.forward(state).ravel()
        for t in [0,1]:
            use=side==t
            assert np.count_nonzero(use)>=2
            adv[use]=(adv[use]-adv[use].mean())/max(.1,adv[use].std())
        for step in range(6):
            ratio,gradient=evaluate()
            kl=float(np.mean(ratio-1-np.log(ratio)))
            if kl>.013: break
            factor=adv*ratio*np.where(adv>0,ratio<1.2,ratio>.8)
            policy.backward(gradient(factor))
            critic.backward((np.clip(critic.forward(state).ravel()-returns,-4,4)/n)[:,None])
        l2=float(np.sqrt(sum(((a-b)**2).sum() for a,b in zip(policy.params,self.start))))
        return dict(samples=n,drift=drift,biased=biased,kl=kl,update=l2)


def describe(rows):
    sides=[s for r in rows for s in r["sides"]]
    result=dict(games=len(rows),legacy=sum(r["legacy"] for r in rows),
                ticks=sum(r["time"] for r in rows),shots=sum(r["shots"] for r in rows),
                calls=np.sum([s["calls"] for s in sides],axis=0).tolist(),
                ledger=max(s["ledger"] for s in sides),charged=sum(s["fee"]>0 for s in sides),
                fees=sum(s["fee"] for s in sides),excess=sum(s["front"]["excess_seconds"] for s in sides),
                peak=max(s["front"]["peak_badges"] for s in sides),
                scoring=sum(r["sides"][0]["scores"]+r["sides"][1]["scores"]>0 for r in rows))
    return result


def compare(rows):
    assert len(rows)>0 and len(rows)%2==0
    for x,y in zip(rows[::2],rows[1::2]):
        assert x["seed"]==y["seed"] and [x["team"],y["team"]]==[0,1]
    result=describe(rows)
    for k in ["quality","scores","held","tk","ready","losses","due","cash","orders","land","air","service","fee",
              "penalty","excess_seconds","shared_seconds","peak_badges"]:
        # JSON.parse_string turns the job's side into a Godot float.
        values=np.array([[s[k] if k in s else s["front"][k] for s in [r["sides"][int(r["team"])^i] for i in [0,1]]] for r in rows])
        d=(values[:,0]-values[:,1]).reshape(-1,2).mean(axis=1)
        err=1.96*d.std(ddof=1)/np.sqrt(len(d)) if len(d)>1 else 0.
        result[k]=dict(candidate=float(values[:,0].mean()),base=float(values[:,1].mean()),diff=float(d.mean()),
                       interval=[float(d.mean()-err),float(d.mean()+err)],wld=[int((d>1e-7).sum()),int((d< -1e-7).sum()),int((abs(d)<=1e-7).sum())])
    return result


def main(args):
    out=args.out.resolve()
    initial=load(out.parent/"baseline.json")
    policy=copy.deepcopy(initial)
    agents=[Head(i,initial,rate) for i,rate in enumerate([.0014,.00165,.00095,.008,.00052])]
    history=[]
    for ep in range(1,args.epochs+1):
        descriptor=jobs(64210800+100*(ep-1),20,"train",560 if ep%2 else 640,"arena" if ep==1 else "mixed")
        rows,samples=generate(out,f"train{ep:02d}",policy,descriptor)
        stats=describe(rows)
        report=dict(epoch=ep,stats=stats)
        for head,agent,batch in zip(NAMES,agents,samples):
            report[head]=agent.fit(batch)
            agent.export(policy)
        policy.update(run="scale-deployment",round=initial["round"]+ep)
        save(out/f"model{ep:02d}.json",policy)
        print("fit",ep,stats,[len(batch) for batch in samples],flush=True)
        history.append(report)
        save(out/"learning.json",history)
        if ep%args.interval==0 or ep==args.epochs:
            rows,_=generate(out,f"dev{ep:02d}",policy,jobs(64640000,args.dev,"eval",640,"mixed"))
            report["dev"]=compare(rows)
            save(out/"learning.json",history)
            print("dev",ep,report["dev"]["quality"],report["dev"]["scores"],flush=True)
    # Freeze before the unseen evaluation. Only development scores may rank
    # checkpoints. Keep each submodel in its own file to avoid publishing
    # a superseded copy of another team's tactics or air policy.
    finalists=[r for r in history if "dev" in r]
    winner=max(finalists,key=lambda r:r["dev"]["quality"]["diff"])
    epoch=winner["epoch"]
    policy=load(out/f"model{epoch:02d}.json")
    save(out/"selection.json",dict(epoch=epoch,dev=winner["dev"]))
    for key in ["formation","economy"]:
        save(out/f"selected_{key}.json",policy[key])
    save(out/"selected_heads.json",{k:policy[k] for k in NAMES[:3]})
    if args.test:
        report={}
        for label,first,count,horizon,field,legacy in [
            ("live",64930000,args.test,700,"mixed",False),
            ("historic",64940000,args.legacy,640,"mixed",True),
            ("maps",64950000,args.maps,1000,"maps",False)]:
            if not count: continue
            rows,_=generate(out,label,policy,jobs(first,count,"eval",horizon,field,legacy))
            report[label]=compare(rows)
            save(out/"test.json",report)
            print(label,report[label]["quality"],report[label]["scores"],flush=True)


if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("--out",type=Path,required=True)
    parser.add_argument("--epochs",type=int,default=8)
    parser.add_argument("--interval",type=int,default=2)
    parser.add_argument("--dev",type=int,default=12)
    parser.add_argument("--test",type=int,default=32)
    parser.add_argument("--legacy",type=int,default=12)
    parser.add_argument("--maps",type=int,default=8)
    main(parser.parse_args())
