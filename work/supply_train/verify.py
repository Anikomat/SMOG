from collect import load,D
import os,json,statistics
path=D.parents[1]/"godot/assets/freight.json"
assert path.read_bytes()==(D/"freight.json").read_bytes()
def summary(batch):
    return {k:statistics.mean(r[k] for r in batch) for k in ("utility","delivered","loss","dead","time","calls")}
report={}
for mixed,seed in [(False,960000),(True,950000)]:
    os.environ["SMOG_MIXED_PATROL"]=str(int(mixed))
    label="fallback" if mixed else "independent"
    rows=load(path.as_posix(),seed,12,label)
    a,b=rows[::2],rows[1::2]
    assert len(a)==72 and all(p["seed"]==q["seed"] for p,q in zip(a,b))
    summary_row=dict(baseline=summary(a),candidate=summary(b),pairs=len(a))
    report[label]=summary_row
    print(label,summary_row,flush=True)
    (D/"verification.json").write_text(json.dumps(report,indent=1))
