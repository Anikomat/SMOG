"""Summarize a single verified trace without accessing a live match."""
import json
import argparse
import collections
from pathlib import Path


def summarize(path, verbose=False, compare=False):
    data=json.loads(path.read_text(encoding="utf-8-sig"))
    assert data["match"] or compare, "Replay diverged from the stored holdout"
    events=data["events"]
    acts=[e for e in events if e["event"]=="activate"]
    commands=[e for e in events if e["event"]=="command"]
    buys=[e for e in events if e["event"]=="buy"]
    print("seed",int(data["seed"]),"side",data["team"],data["map"],"radius",data["radius"],"points",data["points"])
    print("buys",len(buys),"manual",sum(e["event"]=="input" for e in events),
          "activation",len(acts),"outside_planner",[(e["tick"],e["g"]["group"]) for e in acts if e["planner"]!=e["g"]["group"]],
          "without_board",sum(not e["board"] for e in commands),"reviews",len(commands))
    active={}
    spans=[]
    inside=collections.defaultdict(list)
    peak=0
    for f in data["frames"]:
        at=collections.defaultdict(list)
        for g in f["groups"]:
            if g["flag"]>=0 and g["active"]: at[g["flag"]].append(g)
        multi={k:tuple(g["group"] for g in groups) for k,groups in at.items() if len(groups)>1}
        for k,record in list(active.items()):
            if record["groups"]!=multi.get(k):
                spans.append(record)
                del active[k]
        for k,ids in multi.items():
            peak=max(peak,len(ids))
            if k not in active: active[k]=dict(flag=k,start=f["tick"],groups=ids)
            active[k]["end"]=f["tick"]
            for g in at[k]:
                inside[g["group"]].append((f["tick"],g))
    spans.extend(active.values())
    print("overlap",[(s["flag"],s["start"],s["end"],s["groups"]) for s in spans if verbose or len(s["groups"])==peak])
    for gid,samples in inside.items():
        print("group",gid,"ticks",samples[0][0],samples[-1][0],"seconds",len(samples),
              "goal/screen",dict(collections.Counter((g["flag"],g["objective"],bool(g["screen"])) for t,g in samples)),
              "moving",sum(g["moving"]>0 for t,g in samples),"contact",sum(g["contact"]>0 for t,g in samples),
              "aim_inside",sum(bool(g["aim_inside"]) for t,g in samples))
        if verbose:
            for e in events:
                g=e.get("g",{})
                if g.get("group")!=gid or e["tick"]>samples[-1][0]+20:continue
                if e["event"] not in ("buy","command"): continue
                print(e["tick"],e["event"],"plan",g["order"],"target",g["objective"],"pin",g["pin"],"screen",g["screen"],
                      "line",g["line"],"demand",e.get("board",{}).get("required"),"claim",e.get("claim"),"due",g["due"])
            for t,g in samples[::5]:
                print(t,"occupying",g["flag"],"pin",g["pin"],"aim",g["goals"],"bearer",g["bearer"],"moving",g["moving"],"contact",g["contact"])


if __name__=="__main__":
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("trace",nargs="+",type=Path)
    cli.add_argument("--verbose",action="store_true")
    cli.add_argument("--compare",action="store_true")
    args=cli.parse_args()
    for fn in args.trace: summarize(fn,args.verbose,args.compare)
