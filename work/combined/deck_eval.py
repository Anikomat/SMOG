"""Additional held-out games for the frozen winner of deck_fit.py."""
import argparse
from pathlib import Path
from deck_fit import fit, MAPS, sheet

def games(decks):
    for idx,name in enumerate(MAPS):
        seed=(75520000 if decks else 75640000)+idx
        # A second deck on each map, independent of its short-horizon pair.
        stock=sheet((idx+3)%8,seed)
        for side in (0,1):
            job=dict(seed=seed,map=name,side=side,legacy=False,ticks=1800 if decks else 1200,
                     cash=2160,rate=1.,enforce_base=False,capture_log=True)
            if decks:job["decks"]=[stock,stock]
            yield job

def run(root):
    target=root/"run"
    ep=fit.load(target/"selection.json")["epoch"]
    policy=fit.load(target/f"model{ep:02d}.json")
    report={}
    for name in ("long_maps","open_market"):
        rows,_=fit.generate(target,name,policy,list(games(name=="long_maps")),
                            project=root/"snapshot",shard_size=1,serial=True,workers=4 if not (target/"test.json").exists() else 8)
        report[name]=fit.compare(rows)
        fit.save(target/"additional.json",report)
        print(name,report[name]["quality"],report[name]["scores"],flush=True)

if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("output",type=Path)
    run(parser.parse_args().output.resolve())
