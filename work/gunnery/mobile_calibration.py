"""Use development data only to price braking and stopping separately.

Only the output layer's stop bias and the existing decision margin change.
Accept a dev candidate only if walking progress and total progress are
within half a percentage point of the installed model.
"""
from retrain import Experiment, load, save, np, argparse, Path, copy
import fit
from paired_check import check


def calibrate(args):
    original = args.out.resolve()
    args.out = original/"calibrated"
    args.stage, args.fit, args.refine = "mobile", True, False
    run = Experiment(args)
    dev = [row for path in sorted((original/"mobile/dev").glob("*.json")) for row in load(path)]
    assert len(dev)==load(original/"mobile/report.json")["cases"]["dev"][2]
    fit.dataset = lambda _: dev
    batch = fit.prepare("dev")
    def assess(data, model):
        score = fit.predict(fit.decode(model),data[0])[0]
        return fit.stats(data,fit.choose(score,data[2],model["margin"]))
    def meets(old, new):
        return (new["travel"]>=max(.85,old["travel"]-.005)
                and new["by_role"]["infantry"]["travel"]>=old["by_role"]["infantry"]["travel"]-.005
                and new["by_order"]["column"]["travel"]>=.98
                and new["shots"]>=.97*new["n"] and new["hits"]>=old["hits"])
    installed = load(run.incumbent)
    base=assess(batch,installed)
    best=None
    for root in (original,original/"recheck"):
        model = load(root/"mobile/mobile_fire.json")
        pred=fit.predict(fit.decode(model),batch[0])[0]
        for slow in range(2,65,4):
            for stop in range(10,95,4):
                bias=(slow-stop)*.001
                results=fit.stats(batch,fit.choose(pred+np.array([0.,bias]),batch[2],slow*.001))
                if not meets(base,results) or (best and best["stats"]["utility"]>=results["utility"]):
                    continue
                candidate=copy.deepcopy(model)
                candidate["margin"]=slow*.001
                candidate["run"]="scale-mobile-calibrated"
                candidate["layers"][-1]["b"][1]=round(candidate["layers"][-1]["b"][1]+bias,8)
                best=dict(epoch=model["epoch"],slow=slow,stop=stop,stats=results)
                selection=candidate
    if not best or best["stats"]["utility"]<=base["utility"]:
        raise RuntimeError("No candidate passed the dev mobility gate")
    save(run.out/run.name,selection)
    save(run.out/"dev.json",dict(baseline=base,candidate=best))
    rows=run.samples("test",57490000,8400)
    fit.dataset=lambda _:rows
    data=fit.prepare("test")
    old=assess(data,installed)
    new=assess(data,selection)
    gain=new["utility"]-old["utility"]
    report=dict(cases=dict(test=[57490000,8400,len(rows)]),incumbent=old,selected=new,gain=gain,
                passed=meets(old,new) and gain>0 and new["paired_hit_interval"][0]>0)
    save(run.out/"report.json",report)
    check("mobile",args.out,args.project)
    pred=fit.predict(fit.decode(selection),data[0])[0]
    actions=fit.choose(pred,data[2],selection["margin"])
    path=run.out/"parity.json"
    save(path,[[x.tolist(),y.tolist(),int(a)] for x,y,a in zip(data[0],pred,actions)])
    run.engine("parity","stability",(run.out/run.name).as_posix(),path.as_posix())
    print((run.out/"parity.log").read_text(encoding="utf-8"))


if __name__=="__main__":
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--project",type=Path,required=True)
    cli.add_argument("--out",type=Path,required=True)
    cli.add_argument("--workers",type=int,default=1)
    calibrate(cli.parse_args())
