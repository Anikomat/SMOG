"""On-policy joint mobilisation, composition and mission PPO with live tactics."""
import argparse,json,time,importlib.util,sys
from pathlib import Path
HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[1]
spec=importlib.util.spec_from_file_location("mobilize",HERE.parent/"mobilization/train.py")
sim=importlib.util.module_from_spec(spec)
spec.loader.exec_module(sim)
from train_command import Scorer,update,save,np,RNG,contrast
sim.HERE=HERE
p=argparse.ArgumentParser()
p.add_argument("--verify",action="store_true")
p.add_argument("--evaluate",action="store_true",help="Replay the base asset set after game rules change")
for k,v in dict(workers=12,batch=24,epochs=9,dev=12,test=32).items(): p.add_argument("--"+k,type=int,default=v)
args=sim.args=p.parse_args()
args.joint=True

def load(net,layers):
    for i,l in enumerate(layers):
        net.params[2*i][:]=np.asarray(l["w"]).reshape(net.params[2*i].shape)
        net.params[2*i+1][:]=l["b"]

def preferences(net):
    # Matched module pairs: scarcity of guns/screens, terrain, exposed armour.
    x=RNG.random((192,20))
    x[:,:6]=RNG.dirichlet([1]*6,len(x))
    x[:,9]=(x[:,9]>.5)
    for i,k in [(16,4),(18,3),(14,0),(13,2),(12,6)]: x[:,i]*=x[:,k]
    y=-.45*x[:,7]-2*x[:,10]-1.3*x[:,11]+3*x[:,12]+1.8*x[:,13]+1.8*x[:,14]+.7*x[:,15]+5.1*x[:,16]+.75*x[:,17]+1.3*x[:,18]+.35*x[:,19]
    net.backward(.14*(net.forward(x).ravel()-y)[:,None]/len(x))

def read(file): return json.loads(file.read_text())
def stats(rows):
    d=sim.summarize(rows)
    for name in ("flanks","gains","gun_presence"):
        d[name]=[sum(r[name][r["team"]^s] for r in rows) for s in [0,1]]
    d["gun_calls"]=sum(r["gun_calls"] for r in rows)
    return d

def run():
    best,command=HERE/"joint_best.json",HERE/"mission_best.json"
    if not (args.verify or args.evaluate):
        a=[Scorer(rate) for rate in (.0015,.0025,.0013)]
        c=[Scorer(.009) for _ in a]
        initial=read(HERE/"initial.json")
        load(a[0],initial["dispatch"])
        load(a[1],initial["mix"])
        load(a[2],read(HERE/"original_command.json")["layers"])
        current=HERE/"joint_current.json"
        args.command=HERE/"mission_current.json"
        def write(epoch):
            save(current,dict(schema="mobilization1",epoch=epoch,dispatch=a[0].model(epoch)["layers"],mix=a[1].model(epoch)["layers"]))
            save(args.command,a[2].export(epoch))
        for _ in range(24): preferences(a[1])
        write(0)
        history=[]
        top=-np.inf
        for i in range(1,args.epochs+1):
            start=time.monotonic()
            rows,samples=sim.rollout(current,2400000+(i-1)*args.batch,args.batch,"train")
            record=dict(epoch=i,episodes=i*args.batch)
            for j,key in enumerate(["dispatch","mix","mission"]):
                record[key]=update(a[j],c[j],samples[j],[None,preferences,contrast][j])
            write(i)
            if i%3==0 or i==args.epochs:
                dev=stats(sim.rollout(current,2500000,args.dev,"paired")[0])
                record["dev"]=dev
                quality=dev["margin"]+.0015*(dev["value"][0]-dev["value"][1]+dev["losses"][1]-dev["losses"][0])
                if quality>top and dev["expanded"] and sum(dev["support"][5:8]) and dev["flanks"][0]:
                    top=quality
                    save(best,read(current))
                    save(command,read(args.command))
                save(HERE/f"deployment_{i}.json",read(current))
                save(HERE/f"mission_{i}.json",read(args.command))
            record["seconds"]=round(time.monotonic()-start,2)
            history.append(record)
            save(HERE/"joint_progress.json",history)
            print(i,[len(t) for t in samples],record["seconds"],record.get("dev",""),flush=True)
        if not np.isfinite(top): raise RuntimeError("no qualifying joint checkpoint")
    else:
        best=ROOT/"godot/assets/deployment.json"
        command=ROOT/"godot/assets/command.json"
    if args.evaluate:
        sim.HERE=HERE/"current"
        sim.HERE.mkdir(exist_ok=True)
        args.opponent=HERE
        args.squad=ROOT/"godot/assets/tactics.json"
        args.horizon=480
        args.arena="arena"
    args.command=command
    report=dict(epoch=read(best)["epoch"])
    for mode in ["paired","legacy"]:
        rows=sim.rollout(best,2600000,args.test,mode)[0]
        path=HERE/(("current_" if args.evaluate else "")+mode+".json")
        if args.verify:
            if read(path)!=rows: raise RuntimeError("mismatch: "+mode)
        else: save(path,rows)
        report[mode]=stats(rows)
        print(mode,report[mode],flush=True)
    save(HERE/(("current_" if args.evaluate else "")+("joint_verify.json" if args.verify else "joint_report.json")),report)
if __name__=="__main__": run()
