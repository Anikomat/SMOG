"""Build partial promotion assets in a fresh directory for integration tests.

Only the explicitly selected keys are copied from this training run.
In particular, never restore the training snapshot's tactics or air policy.
"""
import argparse
import json
from pathlib import Path


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def write(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False, indent=1, allow_nan=False)+"\n",encoding="utf-8")


def stage_models(stage, assets, target, keys, epoch=None):
    if target.exists():
        raise FileExistsError("Choose a new staging directory")
    if epoch is None:
        epoch=read(stage/"selection.json")["epoch"]
    model=read(stage/f"model{epoch:02d}.json")
    history=read(stage/"learning.json")[:epoch]
    if len(history)!=epoch or history[-1]["epoch"]!=epoch:
        raise RuntimeError("Training history is incomplete")
    names=("mission","dispatch","mix","formation","economy")
    outputs={}
    for key in keys:
        if key not in names: raise ValueError(key)
    if any(k in keys for k in names[:3]):
        bundle=read(assets/"validated_ai.json")
        assert model["schema"]==bundle["schema"]=="combined1"
        for k in names[:3]:
            if k not in keys: continue
            assert [(len(l["w"]),len(l["b"])) for l in model[k]]==[(320,16),(192,12),(12,1)]
            bundle[k]=model[k]
        outputs["validated_ai.json"]=bundle
    if "formation" in keys:
        original=read(assets/"formation_policy.json")
        cfg=model["formation"]
        assert original["schema"]==cfg["schema"]=="formation-2"
        assert original["features"]==cfg["features"] and len(cfg["weights"])==324
        cfg["label"]=f"scale-joint-{epoch:02d}"
        cfg["training"]=dict(method="PPO",epochs=epoch,discount=.96,
            matches=sum(h["stats"]["games"]-h["stats"]["legacy"] for h in history),
            decisions=sum(h["formation"]["samples"] for h in history))
        outputs["formation_policy.json"]=cfg
    if "economy" in keys:
        air=read(assets/"air_policy.json")
        cfg=model["economy"]
        assert air["economy"]["schema"]==cfg["schema"]=="procurement-1"
        assert cfg["shape"]==[24,12,8,8] and len(cfg["weights"])==476
        cfg["label"]=f"scale-joint-{epoch:02d}"
        cfg["objective"]="scale-frontage-joint"
        air["economy"]=cfg
        outputs["air_policy.json"]=air
    target.mkdir(parents=True)
    for name,obj in outputs.items():
        write(target/name,obj)
    return list(outputs)


if __name__=="__main__":
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("stage",type=Path)
    cli.add_argument("--assets",type=Path,required=True)
    cli.add_argument("--target",type=Path,required=True)
    cli.add_argument("--keys",nargs="+",required=True,choices=["dispatch","mix","mission","formation","economy"])
    cli.add_argument("--epoch",type=int)
    args=cli.parse_args()
    print(stage_models(args.stage,args.assets,args.target,args.keys,args.epoch))
