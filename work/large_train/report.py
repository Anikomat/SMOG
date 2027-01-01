"""Check coverage, export weights, summarize paired simulations."""
from joint import D,keys,idx,base,names
from pathlib import Path
import json,numpy as np
J=D/'joint'
def read(name):
    return json.loads((J/(name+'.json')).read_text())
def summarize(a,b):
    assert len(a)==len(b)
    assert all(all(x[k]==y[k] for k in ('seed','map','ticks','variant','extent')) for x,y in zip(a,b))
    assert len(set(x['seed'] for x in a))==len(a)
    delta=np.array([y['score']-x['score'] for x,y in zip(a,b)])
    boots=np.random.default_rng(5731).choice(delta,(20000,len(delta))).mean(axis=1)
    cols='score flags own enemy advance reinforcement air'.split()
    mean=lambda rows:{k:round(float(np.mean([r[k] for r in rows])),3) for k in cols}
    return dict(pairs=len(a),higher=int(sum(delta>0)),lower=int(sum(delta<0)),base=mean(a),candidate=mean(b),
        diff=round(float(delta.mean()),3),ci95=np.percentile(boots,[2.5,97.5]).round(3).tolist(),
        by_map={m:round(float(np.mean([d for d,x in zip(delta,a) if x['map']==m])),3) for m in ('moscow','four_lakes')})
a=read('validation')
b=read('large_validation')
assert len(a)==24 and len(b)==16
stats={}
for tag,p,q in [('candidate5',a[1::2],read('main_large')),('combined',read('combined_short'),b[1::2])]:
    stats[tag]={'short':summarize(a[::2],p),'large':summarize(b[::2],q)}
    stats[tag]['all']=summarize(a[::2]+b[::2],p+q)
    cfg=read(tag)
    assert set(cfg)==set(base) and all(cfg[k]!=base[k] for k in cfg)
    dest=J/tag
    dest.mkdir(exist_ok=True)
    for k,v in cfg.items():
        (dest/(k+'.json')).write_text(json.dumps(v,indent=1))
    (dest/'support_policy.json').write_text(json.dumps(dict(schema='support-1',weights=cfg['support']['weights']),indent=1))
    print(tag,stats[tag])
train=sum([read(f'train{i}') for i in range(6)]+[read(f'force{i}') for i in range(3)],[])
counts={k:sum(r['hits'].get(k,0) for r in train) for k in keys}
# Older short episodes included commander calls in the legacy command count.
counts['command']-=sum(r['hits']['mission'] for r in train if r.get('count_version',1)==1 and r['variant']!=2)
assert min(counts.values())>0 and len(train)==48
stats['training']=dict(params=int(idx.size),calls=counts,games=len(train),maps={m:sum(r['map']==m for r in train) for m in ('moscow','four_lakes')})
tr=json.loads((D/'train.json').read_text())
test=json.loads((D/'test.json').read_text())
stats['freight']=dict(rollouts=len(tr),usable=sum(bool(r['x']) for r in tr))
for n,p in [('base',-1),('candidate',-2)]:
    rows=[x for x in test if x['pick']==p]
    assert len(rows)==72 and len(set((x['seed'],x['lane']) for x in rows))==72
    stats['freight'][n]={k:round(sum(r[k] for r in rows),3) for k in ['dead','delivered','loss','utility']}
print(stats['training'],stats['freight'])
(D/'results.json').write_text(json.dumps(stats,indent=1))
