from pathlib import Path
D=Path(__file__).resolve().parent
import os,json
os.environ["OPENBLAS_NUM_THREADS"]="1"
import numpy as np
raw=json.loads((D/"train.json").read_text())
raw=[r for r in raw if r["x"]]
key=lambda r:(r['seed'],r['lane'])
groups=[[i for i,r in enumerate(raw) if key(r)==k] for k in sorted(set(map(key,raw)))]
groups=[g for g in groups if len(g)>1]
x=np.array([r["x"] for r in raw])
y=np.array([r["utility"] for r in raw])
z=np.array([[r["delivered"],r["loss"],r["dead"]] for r in raw])
base=x[:,-1]*5
train,dev=[g for g in groups if raw[g[0]]['seed']<990108],[g for g in groups if raw[g[0]]['seed']>=990108]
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
path=D/"candidate.json"
path.write_text(json.dumps(model,indent=1))
