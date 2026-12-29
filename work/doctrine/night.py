"""Local CPU league. No API calls. Stop by creating work/night/STOP."""
import datetime as dt,os,time,json,sys,traceback,ctypes,subprocess
from pathlib import Path
deadline=min(time.time()+21600,float(sys.argv[1]))
sys.argv=sys.argv[:1]
from prime import ppo
from joint import sim,args,load,preferences,contrast,update,read,np,save,Scorer,stats,ROOT
BASE=ROOT/"godot/assets"
HOME=ROOT/"work/night"
HOME.mkdir(exist_ok=True)
START=time.time()
RUN=HOME/dt.datetime.now().strftime("%Y%m%d_%H%M%S")
RUN.mkdir()
args.workers=10
sim.HERE=ppo.HERE=RUN
ppo.args=args
args.opponent=RUN/"champion"
args.opponent.mkdir()
args.command=RUN/"command.json"
args.squad=RUN/"squad.json"
dep=RUN/"deployment.json"
published=BASE/"validated_ai.json"
status=dict(pid=os.getpid(),workers=args.workers,started=dt.datetime.fromtimestamp(START).isoformat(timespec="seconds"),
    until=dt.datetime.fromtimestamp(deadline).isoformat(timespec="seconds"),directory=RUN.name,round=0,
    trained=0,backtests=0,promotions=0,errors=0)
def status_line(stage,**kw):
    status.update(kw,stage=stage,updated=dt.datetime.now().isoformat(timespec="seconds"))
    save(HOME/"status.json",status)
    print(status["updated"],stage,status["round"],status["trained"],status["backtests"],flush=True)

def guard(stage):
    remain=deadline-time.time()
    if remain<45 or (HOME/"STOP").exists(): raise StopIteration
    args.timeout=min(320,int(remain)-10)
    status_line(stage)

def export_baseline():
    if published.exists(): return read(published)
    d=read(BASE/"deployment.json")
    return dict(schema="combined1",dispatch=d["dispatch"],mix=d["mix"],mission=read(BASE/"command.json")["layers"],tactics=read(BASE/"tactics.json"))
def league(bundle):
    save(args.opponent/"initial.json",dict(schema="mobilization1",dispatch=bundle["dispatch"],mix=bundle["mix"]))
    save(args.opponent/"original_command.json",dict(schema="mission1",layers=bundle["mission"]))
    save(args.opponent/"tactics.json",bundle["tactics"])

def compare(first,n,steps,maps=False):
    guard("四张实机地图换边回测" if maps else "留出场景换边回测")
    args.arena="maps" if maps else "arena"
    args.horizon=steps
    rows=sim.rollout(dep,first,n,"paired")[0]
    status["backtests"]+=len(rows)
    d=stats(rows)
    diffs=np.array([r["scores"][r["team"]]-r["scores"][1-r["team"]] for r in rows]).reshape(-1,2).mean(1)
    d.update(low=float(diffs.mean()-1.645*diffs.std(ddof=1)/np.sqrt(n)),seed=first,ticks=steps)
    save(RUN/f"test_{first}.json",rows)
    return d

def candidate(r,base):
    league(base)
    # Each new challenger starts from the last accepted pair. Vary horizons,
    # seeds and learning rates instead of indefinitely drifting on one arena.
    seed=3100000+r*10000
    tactical=ppo.Actor(0,.0007+.00022*(r%3))
    load(tactical,base["tactics"]["squad"])
    value=ppo.Actor(0,.008)
    actors=[Scorer(v) for v in (.001,.0015,.0009)]
    critics=[Scorer(.008) for _ in actors]
    for a,k in zip(actors,["dispatch","mix","mission"]): load(a,base[k])
    for _ in range(5+5*(r%4)): preferences(actors[1])
    def checkpoint():
        save(args.squad,dict(base["tactics"],squad=tactical.export()))
        save(dep,dict(schema="mobilization1",dispatch=actors[0].model(r)["layers"],mix=actors[1].model(r)["layers"]))
        save(args.command,actors[2].export(r))
    checkpoint()
    record=dict(round=r,seed=seed,samples=[])
    for i in range(4):
        guard("六兵种战术训练")
        rows,data=ppo.roll(args.squad,seed+i*100,40,"drill")
        counts,drift=ppo.update(0,tactical,value,data)
        if not np.all(counts[:6]>0): raise RuntimeError("missing role")
        status["trained"]+=len(rows)
        checkpoint()
        guard("出兵、编制、群指挥双边 PPO")
        args.horizon=[360,480,600,720][(i+r)%4]
        args.arena="arena"
        rows,samples=sim.rollout(dep,seed+500+i*100,20,"train")
        results=[]
        for j,a in enumerate(actors):
            results.append(update(a,critics[j],samples[j],[None,preferences,contrast][j]))
        record["samples"].append(dict(roles=counts.tolist(),error=drift,heads=results))
        status["trained"]+=len(rows)
        checkpoint()
        save(RUN/"latest_progress.json",record)
    d=record["screen"]=compare(seed+1200,20,600)
    status["last_screen"]=d["margin"]
    diverse=(d["mixes"]>=6 and d["expanded"]>0 and d["flanks"][0]>0 and min(d["gates"])>0
        and sum(d["support"][5:8])>=.035*d["orders"])
    # Periodic map tests even when all synthetic challenges fail.
    eligible=diverse and d["margin"]>0 and d["lead"]*2+d["tie"]>=d["games"]
    if eligible or r%3==1:
        maps=record["maps"]=compare(seed+3000,4,1000,True)
        status["last_maps"]=maps["margin"]
        eligible=eligible and maps["margin"]>=0 and maps["losses"][0]<=maps["losses"][1]*1.2+40
    if eligible:
        held=record["held"]=compare(seed+5000,50,720)
        eligible=held["low"]>0 and held["losses"][0]<=1.08*held["losses"][1] and held["gains"][0]>0 and sum(held["support"][5:8])>=.035*held["orders"]
    record["accepted"]=bool(eligible)
    if eligible:
        guard("新模型复测与发布")
        # Re-run the first real map pair, requiring exact numerical replay.
        args.arena="maps"
        args.horizon=1000
        confirm=sim.rollout(dep,seed+3000,1,"paired")[0]
        status["backtests"]+=len(confirm)
        if confirm!=read(RUN/f"test_{seed+3000}.json")[:2]: raise RuntimeError("replay differed")
        bundle=dict(schema="combined1",round=r,run=RUN.name,mission=read(args.command)["layers"],
            dispatch=read(dep)["dispatch"],mix=read(dep)["mix"],tactics=read(args.squad))
        check=RUN/f"accepted_{r}.json"
        save(check,bundle)
        res=subprocess.run([str(sim.ENGINE),"--headless","--path",str(ROOT/"godot"),"--log-file",str(RUN/"smoke.log"),
          "--script","tests/check_bundle.gd","--",check.as_posix()],capture_output=True,timeout=min(30,args.timeout),
          creationflags=subprocess.CREATE_NO_WINDOW)
        if res.returncode or b"ERROR:" in res.stdout+res.stderr or b"BUNDLE PASS" not in res.stdout: raise RuntimeError("bundle smoke test")
        if export_baseline()!=base: raise RuntimeError("active checkpoint changed elsewhere")
        guard("发布已回测模型")
        save(published,bundle)
        status["promotions"]+=1
        status["accepted_round"]=r
    save(RUN/f"round_{r}.json",record)
    with (HOME/"history.jsonl").open("a",encoding="utf8") as f:
        f.write(json.dumps(dict(run=RUN.name,**record),ensure_ascii=False)+"\n")
    status_line("本轮回测完成")

def run():
    # Windows thread-scoped request, no change to the user's power plan.
    ctypes.windll.kernel32.SetThreadExecutionState(0x80000001)
    try:
        save(RUN/"initial_bundle.json",export_baseline())
        errors=0
        while time.time()<deadline-45 and not (HOME/"STOP").exists():
            status["round"]+=1
            try:
                candidate(status["round"],export_baseline())
                errors=0
            except StopIteration: break
            except Exception:
                traceback.print_exc()
                errors+=1
                status["errors"]+=1
                if errors>=3:
                    status_line("连续三次失败，保留已验收模型")
                    return
                time.sleep(3)
        status_line("收到停止标记" if (HOME/"STOP").exists() else "本地任务已到时")
    finally:
        ctypes.windll.kernel32.SetThreadExecutionState(0x80000000)
if __name__=="__main__": run()
