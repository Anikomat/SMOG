"""Recalculate held-out diagnostics from raw paired episodes and frozen assets."""
from scale_fit import Path, argparse, load, save, compare, describe, NAMES, np
import hashlib


def replay_rows(stage):
    rows=load(stage/"rows.json")
    source=[r for path in sorted(stage.glob("*/out.json")) for r in load(path)["rows"]]
    assert source==rows
    return rows


def verify_names(stage):
    sets={}
    for name in ["validated_ai","formation_policy","air_policy"]:
        path=stage.parent/"project/assets"/(name+".json")
        sets[name]=hashlib.sha256(path.read_bytes()).hexdigest()
    baseline=load(stage.parent/"baseline.json")
    assignment=load(stage/"selection.json")
    chosen=load(stage/f"model{assignment['epoch']:02d}.json")
    heads=load(stage/"selected_heads.json")
    assert set(heads)==set(NAMES[:3])
    assert all(chosen[k]==heads[k] for k in NAMES[:3])
    assert chosen["tactics"]==baseline["tactics"]
    for k in NAMES[3:]:
        assert chosen[k]==load(stage/f"selected_{k}.json")
    return dict(initial_sha256=sets,epoch=assignment["epoch"])


def audit(stage):
    result=verify_names(stage)
    history=load(stage/"learning.json")
    used=set()
    dev=set()
    train=[]
    counts={head:0 for head in NAMES}
    errors={head:0. for head in NAMES}
    for record in history:
        ep=record["epoch"]
        batch=replay_rows(stage/f"train{ep:02d}")
        assert describe(batch)==record["stats"]
        for r in batch:
            assert r["team"]==-1 and r["seed"] not in used|dev
            used.add(r["seed"])
        train.extend(batch)
        for head in NAMES:
            counts[head]+=record[head]["samples"]
            errors[head]=max(errors[head],record[head]["drift"])
        if "dev" in record:
            rows=replay_rows(stage/f"dev{ep:02d}")
            assert compare(rows)==record["dev"]
            seen={r["seed"] for r in rows}
            assert not seen&used and len(seen)*2==len(rows)
            if dev: assert seen==dev
            dev=seen
    result.update(train=describe(train),samples=counts,errors=errors,dev_pairs=len(dev),
                  biased=sum(e["mission"]["biased"] for e in history))
    out=load(stage/"test.json")
    for label,summary in out.items():
        rows=replay_rows(stage/label)
        assert compare(rows)==summary
        seeds={r["seed"] for r in rows}
        assert not seeds&(used|dev) and len(seeds)*2==len(rows)
        used.update(seeds)
        by_map={}
        for m in sorted({r["map"] for r in rows}):
            group=compare([r for r in rows if r["map"]==m])
            by_map[m]={k:group[k]["diff"] for k in ["quality","scores","fee","ready","losses","air","service"]}
        result[label]=dict(summary,by_map=by_map)
        print(label,summary["quality"],summary["scores"],summary["fee"])
    save(stage/"audit.json",result)
    return result


if __name__=="__main__":
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("stage",type=Path)
    audit(cli.parse_args().stage)
