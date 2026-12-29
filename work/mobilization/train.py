"""Two PPO heads trained from actual purchases and common outcomes in Godot."""
import os,sys,json,time,argparse,subprocess
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[1]
sys.path.insert(0,str(HERE.parent/"selfplay"))
from train_command import Scorer,update,save,ENGINE,np,RNG
LIVE=ROOT/"godot/assets/deployment.json"

def worker(i,first,n,path,mode):
    out=HERE/f"batch{i}.json"
    env=dict(os.environ,APPDATA=str(HERE/f"profile{i}"))
    Path(env["APPDATA"]).mkdir(exist_ok=True)
    cmd=[str(ENGINE),"--headless","--path",str(ROOT/"godot"),"--log-file",str(HERE/f"worker{i}.log"),
         "--script","tests/deployment_arena.gd","--quit-after","2","--",path.as_posix(),out.as_posix(),str(first),str(n),mode]
    if getattr(args,"joint",False): cmd.extend([getattr(args,"opponent",HERE).as_posix(),args.command.as_posix()])
    if getattr(args,"squad",None): cmd.extend([args.squad.as_posix(),str(args.horizon),args.arena])
    res=subprocess.run(cmd,env=env,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=getattr(args,"timeout",240),
                       creationflags=getattr(subprocess,"CREATE_NO_WINDOW",0))
    if res.returncode or b"ERROR:" in res.stdout: raise RuntimeError(res.stdout[-1800:].decode(errors="replace"))
    d=json.loads(out.read_text())
    expected=[(s,t) for s in range(first,first+n) for t in ([-1] if mode=="train" else [0,1])]
    if [(r["seed"],r["team"]) for r in d["rows"]]!=expected: raise ValueError("Incomplete rollout")
    for row in d["rows"]:
        for t in ([0,1] if mode=="train" else [row["team"]]):
            if min(row["calls"][0][t],row["calls"][1][t],row["command"][t])<1 or min(row["money"])<0:
                raise ValueError(row)
    return d

def rollout(path,start,n,mode):
    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        jobs=[pool.submit(worker,i,int(p[0]),len(p),path,mode) for i,p in enumerate(np.array_split(np.arange(start,start+n),min(n,args.workers)))]
        batches=[j.result() for j in jobs]
    return [r for b in batches for r in b["rows"]],[[r for b in batches for r in b["samples"][h]] for h in range(3 if getattr(args,"joint",False) else 2)]

def prior(net,h):
    # Bootstrap candidate rankings, then let both policies learn from matches.
    x=RNG.uniform(size=(240,20))
    if h==0:
        wait=RNG.random(240)<.18
        x[:,0]=wait
        x[:,13]=RNG.random(240)<.28
        x[wait,8:15]=0
        x[:,18:20]=x[:,[1,3]]*wait[:,None]
        y=-1.55*x[:,8]+1.9*x[:,9]-.6*x[:,10]-1.65*x[:,12]+1.2*x[:,13]+.23*x[:,14]+.25*x[:,17]
        y+=.78*x[:,0]-3.6*x[:,18]+1.5*x[:,19]
    else:
        x[:,:6]=RNG.dirichlet([1]*6,240)
        x[:,9]=RNG.random(240)<.5
        y=-.65*x[:,7]-2.6*x[:,10]-1.6*x[:,11]+2*x[:,12]+1.5*x[:,13]+1.4*x[:,14]+1.4*x[:,15]+2*x[:,16]+1.1*x[:,17]+1.8*x[:,18]+.5*x[:,19]
    net.backward((net.forward(x).ravel()-y)[:,None]/len(x))

def summarize(rows):
    stats={"games":len(rows)}
    for k in ("scores","losses","value","money","points"):
        stats[k]=[float(np.mean([r[k][r["team"]^s] for r in rows])) for s in [0,1]]
    ds=np.array([r["scores"][r["team"]]-r["scores"][1-r["team"]] for r in rows])
    events=[e for r in rows for e in r["events"] if e[1]==r["team"]]
    stats.update(lead=int(sum(ds>0)),tie=int(sum(ds==0)),margin=float(ds.mean()),orders=len(events),
        expanded=sum(e[3] for e in events),waits=sum(r["waits"][r["team"]] for r in rows),
        mixes=len({tuple(e[4:6]) for e in events}),gates=np.bincount([e[2] for e in events],minlength=3).tolist(),
        cores=np.bincount([e[4] for e in events],minlength=10).tolist(),support=np.bincount([e[5] for e in events],minlength=9).tolist())
    return stats

def run():
    best=HERE/"best.json"
    if args.verify:
        best=LIVE
    else:
        a=[Scorer(.009),Scorer(.009)]
        c=[Scorer(.01),Scorer(.01)]
        for h in range(2):
            for _ in range(180): prior(a[h],h)
            a[h].lr=.004
        history=[]
        top=-np.inf
        current=HERE/"latest.json"
        def model(epoch):
            return dict(schema="mobilization1",epoch=epoch,dispatch=a[0].model(epoch)["layers"],mix=a[1].model(epoch)["layers"])
        save(current,model(0))
        for epoch in range(1,args.epochs+1):
            t=time.monotonic()
            rows,samples=rollout(current,1700000+(epoch-1)*args.batch,args.batch,"train")
            stat=dict(epoch=epoch,games=args.batch*epoch)
            for h,k in enumerate(("dispatch","mix")):
                stat[k]=update(a[h],c[h],samples[h])
            save(current,model(epoch))
            if epoch%3==0 or epoch==args.epochs:
                dev,_=rollout(current,1800000,args.dev,"dev")
                stats=stat["dev"]=summarize(dev)
                metric=stats["margin"]+.002*(stats["value"][0]-stats["value"][1])+.001*(stats["losses"][1]-stats["losses"][0])
                if metric>top and stats["mixes"]>=3:
                    top=metric
                    save(best,model(epoch))
            stat["seconds"]=round(time.monotonic()-t,1)
            history.append(stat)
            save(HERE/"progress.json",history)
            print(epoch,[len(q) for q in samples],stat["seconds"],stat.get("dev",""),flush=True)
        if not np.isfinite(top): raise ValueError("No diverse policy")
    report=dict(epoch=json.loads(best.read_text())["epoch"],workers=args.workers)
    for mode in ("uniform","legacy"):
        rows,_=rollout(best,1900000,args.test,mode)
        report[mode]=summarize(rows)
        file=HERE/(mode+".json")
        if args.verify:
            if rows!=json.loads(file.read_text()): raise ValueError("Replay differs")
        else: save(file,rows)
        print(mode,report[mode],flush=True)
    save(HERE/("verify.json" if args.verify else "report.json"),report)

if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("--verify",action="store_true")
    for k,v in dict(epochs=12,batch=48,workers=12,dev=16,test=40).items(): p.add_argument("--"+k,type=int,default=v)
    args=p.parse_args()
    run()
