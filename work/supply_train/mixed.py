from collect import load,D
import os,json,statistics
os.environ["SMOG_MIXED_PATROL"]="1"
rows=load((D/"freight.json").as_posix(),950000,12,"mixed")
def summary(batch):
    return {k:statistics.mean(r[k] for r in batch) for k in ("utility","delivered","loss","dead","time","calls")}
a,b=rows[::2],rows[1::2]
assert len(a)==72 and all(p["seed"]==q["seed"] for p,q in zip(a,b))
result=dict(baseline=summary(a),candidate=summary(b),pairs=len(a))
print(result)
(D/"mixed_report.json").write_text(json.dumps(result,indent=1))
