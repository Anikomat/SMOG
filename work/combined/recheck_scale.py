"""Independent paired holdout on updated objective routing. No weight search."""
from scale_fit import Path, argparse, compare, load, save, np, generate, jobs


def detail(rows):
    result=compare(rows)
    for name in ["claims","conceded","first_tick","point_seconds","badge_seconds","nuclear_seconds","barrage_seconds"]:
        val=np.array([[r["sides"][int(r["team"])^j]["front"][name] for j in [0,1]] for r in rows])
        pair=(val[:,0]-val[:,1]).reshape(-1,2).mean(axis=1)
        radius=float(1.96*pair.std(ddof=1)/np.sqrt(len(pair))) if len(pair)>1 else 0.
        result[name]=dict(candidate=float(val[:,0].mean()),base=float(val[:,1].mean()),diff=float(pair.mean()),
                          interval=[float(pair.mean()-radius),float(pair.mean()+radius)])
    result["occupancy"]=[]
    for j in [0,1]:
        by_side=[r["sides"][int(r["team"])^j]["front"] for r in rows]
        seconds=sum(v["badge_seconds"] for v in by_side)
        result["occupancy"].append(dict(claims=sum(v["claims"] for v in by_side),
            episodes_claiming=sum(v["claims"]>0 for v in by_side),episodes_multiple=sum(v["peak_badges"]>=2 for v in by_side),
            peak=max(v["peak_badges"] for v in by_side),badge_seconds=seconds,excess_seconds=sum(v["excess_seconds"] for v in by_side),
            fraction=sum(v["excess_seconds"] for v in by_side)/max(1,seconds)))
    return result


def run(root,stage,policy=None):
    assert load(stage/"selection.json")["epoch"]==8
    enforce_base=policy is None
    if enforce_base:
        policy=load(stage/"model08.json")
        assert load(root/"baseline.json")==load(stage.parent/"baseline.json")
    report={}
    for label,start,n,ticks,field,legacy in [
        ("live",64930000,32,700,"mixed",False),
        ("historic",64940000,12,640,"mixed",True),
        ("maps",64950000,8,1000,"maps",False)]:
        # Offset by a multiple of all layout/budget/income selection periods.
        before=jobs(start,n,"eval",ticks,field,legacy)
        test=jobs(start+9600000,n,"eval",ticks,field,legacy)
        for job,prior in zip(test,before):
            assert {k:v for k,v in prior.items() if k!="seed"}=={k:v for k,v in job.items() if k!="seed"}
            assert job["seed"]%8==prior["seed"]%8
            job["capture_log"]=True
            if not enforce_base: job["enforce_base"]=False
        rows,_=generate(root/"audit",label,policy,test)
        assert len(rows)==n*2 and len({r["seed"] for r in rows})==n
        report[label]=detail(rows)
        report[label]["by_map"]={m:detail([r for r in rows if r["map"]==m]) for m in sorted({r["map"] for r in rows})}
        save(root/"report.json",report)
        print(label,report[label]["quality"],report[label]["occupancy"],flush=True)


if __name__=="__main__":
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("root",type=Path)
    cli.add_argument("stage",type=Path)
    cfg=cli.parse_args()
    run(cfg.root.resolve(),cfg.stage.resolve())
