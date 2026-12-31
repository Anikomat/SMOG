from collect import load,D
import os,json
os.environ["OPENBLAS_NUM_THREADS"]="1"
import numpy as np
raw=json.loads((D/"training.json").read_text())
groups=[[i for i,r in enumerate(raw) if r['seed']==k] for k in sorted(set(r['seed'] for r in raw))]
assert len(groups)==96 and min(map(len,groups))>=3
x=np.array([r["x"] for r in raw])
y=np.array([r["utility"] for r in raw])
z=np.array([[r["delivered"],r["loss"],r["dead"]] for r in raw])
base=x[:,-1]*5
train,dev=groups[:72],groups[72:]
def outcomes(ids,score):
    p=[g[np.argmax(score[g])] for g in ids]
    return [float(y[p].mean()),*z[p].mean(axis=0).tolist()]
print("train",outcomes(train,base),"dev",outcomes(dev,base),"oracle",outcomes(dev,y),flush=True)
rng=np.random.default_rng(6527)
pairs=[(a,b) for g in train for a in g for b in g if y[a]>y[b]+.1]
i,j=np.asarray(pairs).T
weights=np.minimum(12.,y[i]-y[j])
weights/=weights.sum()
w=rng.normal(0,.28,(12,12))
bias=np.zeros(12)
out=rng.normal(0,.05,12)
vars=[w,bias,out]
m=[np.zeros_like(p) for p in vars]
v=[np.zeros_like(p) for p in vars]
best=-np.inf
for step in range(1,501):
    h=np.tanh(x@w.T+bias)
    pred=h@out
    if step in (20,50,100,200,350,500):
        for blend in (.25,.5,1.,2.,3.,5.):
            score=base+blend*np.clip(pred,-2.,2.)
            cv=outcomes(dev,score)
            if cv[0]>best:
                best=cv[0]
                model=dict(schema="freight1",step=step,w=w.ravel().tolist(),bias=bias.tolist(),out=out.tolist(),blend=blend,dev=cv,train=outcomes(train,score))
    grad=-weights/(1.+np.exp(np.clip(pred[i]-pred[j],-32,32)))
    dy=np.bincount(i,grad,len(y))-np.bincount(j,grad,len(y))+.012*pred/len(y)
    dh=dy[:,None]*out*(1.-h*h)
    for p,a,b,g in zip(vars,m,v,[dh.T@x,dh.sum(0),h.T@dy]):
        g+=.0007*p
        a*=.9
        a+=.1*g
        b*=.999
        b+=.001*g*g
        p-=.009*(a/(1-.9**step))/(np.sqrt(b/(1-.999**step))+1e-7)
print("fit",len(pairs),"pairs",model["step"],model["blend"],model["dev"],flush=True)
path=D/"freight.json"
path.write_text(json.dumps(model,indent=1))
test=load(path.as_posix(),940000,16,"routes")
a,b=test[::2],test[1::2]
assert len(a)==96 and all(p["seed"]==q["seed"] for p,q in zip(a,b))
def stats(rows):
    return {k:float(np.mean([r[k] for r in rows])) for k in ("utility","delivered","loss","dead","time","calls")}
d=np.array([q["utility"]-p["utility"] for p,q in zip(a,b)])
ci=rng.choice(d,(10000,len(d))).mean(axis=1)
report=dict(baseline=stats(a),candidate=stats(b),validation_baseline=outcomes(dev,base),validation_candidate=model["dev"],wins=int((d>0).sum()),losses=int((d<0).sum()),interval=np.quantile(ci,[.025,.975]).tolist(),training_pairs=len(pairs),episodes=len(raw),holdout=len(a))
(D/"route_report.json").write_text(json.dumps(report,indent=1))
print(report,flush=True)
