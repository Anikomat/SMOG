"""Rebuild every mission PPO update and paired metric from saved rollouts."""
import argparse
from train_command import Path, Scorer, compare, load, save, np, summary, update


def read_stage(folder):
    jobs=[load(p) for p in sorted(folder.glob("*/games.json"))]
    rows=[r for batch in jobs for r in batch["rows"]]
    observed=load(folder/"rows.json")
    # Tasks are consumed by scenario family, not by alphabetical order.
    assert sorted(observed,key=lambda r:(r["seed"],r["team"]))==sorted(rows,key=lambda r:(r["seed"],r["team"]))
    assert all(r["bypass"]==0 and min(r["boards"])>0 and min(r["calls"])>0 for r in observed)
    assert summary(observed)["fee_error"]<1e-5
    samples=[s for batch in sorted(jobs,key=lambda b:b["rows"][0]["seed"]) for s in batch["samples"]]
    return observed,samples


def audit(project,out,rate):
    active=load(project/"assets/validated_ai.json")["mission"]
    fallback=load(project/"assets/command.json")["layers"]
    assert active==load(out/"incumbent.json")["layers"]
    actor=Scorer(rate)
    critic=Scorer(.006)
    for i,l in enumerate(active):
        actor.params[2*i][:]=np.asarray(l["w"]).reshape(actor.params[2*i].shape)
        actor.params[2*i+1][:]=l["b"]
    history=load(out/"history.json")
    train=[]
    dev_seeds=set()
    ranked=[]
    for h in history:
        epoch=h["epoch"]
        rows,samples=read_stage(out/f"train{epoch:02d}")
        assert summary(rows)==h["data"]
        assert all(len(s)==6 and len(s[1])==len(s[5]) and s[2]<len(s[1]) for s in samples)
        stats=update(actor,critic,samples)
        assert all(stats[k]==h[k] for k in stats)
        assert actor.export(epoch)==load(out/f"epoch{epoch:02d}.json")
        train.extend(rows)
        if "dev" in h:
            dev,_=read_stage(out/f"dev{epoch:02d}")
            assert compare(dev)==h["dev"]
            seeds={r["seed"] for r in dev}
            assert not dev_seeds or dev_seeds==seeds
            dev_seeds=seeds
            ranked.append((h["dev"]["quality"]["gain"],epoch))
    selection=load(out/"selection.json")
    assert max(ranked,key=lambda r:r[0])==(selection["dev_gain"],selection["epoch"])
    assert load(out/"best.json")==load(out/f"epoch{selection['epoch']:02d}.json")
    test,_=read_stage(out/"test")
    train_seeds={r["seed"] for r in train}
    test_seeds={r["seed"] for r in test}
    assert len(test_seeds)*2==len(test) and len(train_seeds)==len(train)
    assert not (train_seeds&dev_seeds or test_seeds&(train_seeds|dev_seeds))
    result=load(out/"test_report.json")
    assert all(result[k]==v for k,v in compare(test).items())
    for kind,stats in result["by_kind"].items():
        assert compare([r for r in test if r["kind"]==kind])==stats
    stats=dict(epochs=len(history),selection=selection,active_equals_fallback=active==fallback,
               train=summary(train),test=summary(test),dev_seeds=len(dev_seeds),holdout_seeds=len(test_seeds),
               decisions=sum(sum(row["decisions"]) for row in history),
               bias_terms=sum(row["biased"] for row in history),max_error=max(row["error"] for row in history),
               exact_updates=True,passed=result["passed"])
    save(out/"audit.json",stats)
    print(stats)


if __name__=="__main__":
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--project",type=Path,required=True)
    cli.add_argument("--out",type=Path,required=True)
    cli.add_argument("--rate",type=float,default=.00115)
    args=cli.parse_args()
    audit(args.project,args.out,args.rate)
