"""Replay all position decisions from an existing run, through the actual engine."""
from retrain import ROOT, Experiment, save, load, np, argparse, Path, sys, ThreadPoolExecutor

sys.path.insert(0,str(ROOT/"work/positions"))
import fit


def verify(args):
    p = args.out.resolve()/"positions"
    model = p/"firing_positions.json"
    rows = [r for path in sorted((p/"test").glob("*.json")) for r in load(path)]
    fit.dataset = lambda _: rows
    data = fit.Data("test")
    net = load(model)
    pred = fit.evaluate(fit.decode(net),data.x)[0]
    picks = data.pick(pred,net["margins"])
    first, count, n = load(p/"report.json")["cases"]["test"]
    assert n==len(rows)
    args.fit = False
    # Place all replay outputs separately.
    args.stage = "positions"
    args.out = p/"verification"
    task=Experiment(args)
    def job(start):
        path=task.out/f"{start}.json"
        task.engine(str(start),"site_drill",path.as_posix(),start,min(660,first+count-start),model.as_posix())
        return load(path)
    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        replay=[r for part in pool.map(job, range(first,first+count,660)) for r in part]
    assert [int(r[0]) for r in replay] == list(data.seeds)
    choices=np.array([int(r[1]) for r in replay])
    choices=np.where(choices<0,-1,data.starts+choices)
    expected=np.where((choices>=0)[:,None],data.act[choices],data.base)
    actual=np.array([r[2] for r in replay])
    mismatches=int((np.max(abs(actual-expected),axis=1)>1e-5).sum())
    result=data.score(choices)
    result.update(discrepancies=int(sum(picks!=choices)),rollout_mismatches=mismatches)
    save(p/"replay.json",result)
    print("sites",n,"off",result["discrepancies"],"mismatch",mismatches,flush=True)
    assert mismatches==0 and result["discrepancies"]<=2
    parity=task.out/"parity.json"
    save(parity,[[x.tolist(),float(y)] for x,y in zip(data.x,pred)])
    task.engine("parity","fire_positions",model.as_posix(),parity.as_posix())
    print((task.out/"parity.log").read_text(encoding="utf-8"))


if __name__=="__main__":
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--project",type=Path,required=True)
    cli.add_argument("--out",type=Path,required=True)
    cli.add_argument("--workers",type=int,default=2)
    cli.add_argument("--refine",action="store_true")
    verify(cli.parse_args())
