"""Replay the worst congestion cases or the frozen 104-game paired suite."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import os
from pathlib import Path
import subprocess
from scale_fit import HERE, ROOT, ENGINE, load, save
from recheck_scale import run


def trace(root,stage,model):
    def task(pair):
        index,side=pair
        source=stage.parent/"response"/"audit"/"live"/index
        jobdir=root/"traces"/index
        jobdir.mkdir(parents=True,exist_ok=True)
        jobs=load(source/"jobs.json")
        original=load(source/"out.json")
        expected=original["rows"][side]
        assert expected["team"]==side and expected["seed"]==jobs[side]["seed"]
        save(jobdir/"jobs.json",jobs)
        save(jobdir/"policy.json",model)
        save(jobdir/"out.json",original)
        out=jobdir/"trace.json"
        cmd=[str(ENGINE),"--headless","--path",str(root/"project"),"--log-file",str(jobdir/"engine.log"),
             "--quit-after","2","-s",str(HERE/"probe_frontage.gd"),"--",jobdir.as_posix(),str(side),out.as_posix(),"compare"]
        p=subprocess.run(cmd,cwd=ROOT,env=dict(os.environ,APPDATA=str(jobdir)),stdout=subprocess.PIPE,
                         stderr=subprocess.STDOUT,timeout=1200,creationflags=getattr(subprocess,"CREATE_NO_WINDOW",0))
        (jobdir/"console.log").write_bytes(p.stdout)
        if p.returncode or b"ERROR:" in p.stdout: raise RuntimeError((jobdir,p.stdout[-600:]))
        d=load(out)
        baseline=expected["sides"][side]
        previous=baseline["front"]
        now=d["summary"][side]
        return dict(seed=int(d["seed"]),side=side,matched=d["match"],
                    peak=[previous["peak_badges"],now["peak_badges"]],
                    excess=[previous["excess_seconds"],now["excess_seconds"]],
                    badge_seconds=[previous["badge_seconds"],now["badge_seconds"]],
                    scores=[baseline["scores"],d["scores"][side]],
                    manual=sum(e["event"]=="input" for e in d["events"]),
                    bypass=sum(e["event"]=="activate" and e["planner"]!=e["g"]["group"] for e in d["events"]))
    pairs=[("030",0),("001",1),("019",0),("024",1)]
    with ThreadPoolExecutor(max_workers=int((root/"workers.txt").read_text().strip())) as pool:
        rows=list(pool.map(task,pairs))
    save(root/"trace_summary.json",rows)
    for row in rows: print(row,flush=True)


if __name__=="__main__":
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("root",type=Path)
    cli.add_argument("stage",type=Path)
    cli.add_argument("mode",choices=["Trace","Full","Both"])
    cli.add_argument("--board-only",action="store_true")
    cli.add_argument("--board",type=Path)
    args=cli.parse_args()
    root,stage=args.root.resolve(),args.stage.resolve()
    model=load(stage/"model08.json")
    if args.board_only:
        model["reference"]=load(stage/"model08.json")
        model["reference"]["objective_base"]=True
    else:
        model["reference"]=load(stage.parent/"baseline.json")
    if args.board:
        obj=load(args.board)
        assert obj["schema"]=="objective-1" and len(obj["weights"])==9
        model["objective"]=obj
    elif args.board_only and not (root/"project/assets/objective_policy.json").exists():
        raise ValueError("Specify --board or install a candidate objective_policy.json in the source snapshot")
    if args.mode in ("Trace","Both"): trace(root,stage,model)
    if args.mode in ("Full","Both"): run(root,stage,model)
