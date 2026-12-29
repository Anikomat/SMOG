"""Learn route outcomes from pairs, with whole scenes held out.

No positions, map ID, opponent visibility state or future values enter the
runtime input. Targets and action outcomes come from Godot; utility weights
are shared with Approach.value. Refit each ablation from the same seed.
"""
from lab import HERE,ROOT,read,write
import sys
sys.path.insert(0,str(ROOT/'work/neural'))
from train import Network,np

SEED=764512
RISK=np.array([1.,.96,.89,.88,1.5,1.7])
CONTRIBUTION=np.array([1.,1.12,1.15,1.22,.6,.1])
LABELS=['risk','damage','progress','contribution']

class Forecast(Network):
    def __init__(self,random):
        self.lr=.004
        self.step=0
        self.params=[]
        for a,b in [(32,16),(16,12),(12,4)]:
            self.params.extend([random.normal(size=(b,a))*np.sqrt(2/(a+b)),np.zeros(b)])
        self.m=[np.zeros_like(p) for p in self.params]
        self.v=[np.zeros_like(p) for p in self.params]

def data(filename='data0.json'):
    rows=read(HERE/filename)['rows']
    # Branches, different neighbours and terrain from a single scene are
    # always together, including in the difference term in the training loss.
    assert len({v[1] for v in rows})==len(rows)
    sizes=np.array([len(row[3]) for row in rows])
    assert sizes.min()>=2 and sizes.max()<=3
    starts=np.cumsum(sizes)-sizes
    roles=np.repeat([row[2] for row in rows],sizes)
    x=np.array([v for row in rows for v in row[3]])
    m=np.array([v for row in rows for v in row[4]])
    assert x.shape[1]==32 and np.isfinite(x).all() and np.isfinite(m).all()
    assert (x[:,:6].argmax(1)==roles).all()
    exposed,bare,seen,shelter,loss,dead,advance,gain,shots,scouting,service,travel=m.T
    # Real observed time, health and progress, with a role-specific credit
    # for effective fire, useful contacts and service. No static path labels.
    contribution=(np.minimum(gain,1.1)*np.choose(roles,[1.,1.,1.,.6,.95,0.])
                 + np.minimum(shots,4)*np.choose(roles,[.022,.022,.024,.015,.012,0.])
                 + np.minimum(scouting,1)*np.where(roles==3,.72,.08)
                 + np.minimum(service/10.,1.)*(roles==5))
    y=np.column_stack([.58*exposed+.42*bare,loss+.48*dead,advance,contribution])
    # Stable split by independent scenario seed, no operating policy evaluated here.
    held=np.array([row[1]%11 in (0,3) for row in rows])
    assert np.isfinite(y).all() and held.any() and (~held).any()
    return x,y,m,starts,sizes,roles,held

def objective(y,k):
    return CONTRIBUTION[k]*y[:,3]+.85*y[:,2]-RISK[k]*(1.4*y[:,1]+.85*y[:,0])

def centered(y,offset,length):
    pooled=np.add.reduceat(y,offset,axis=0)/length[:,None]
    return y-np.repeat(pooled,length,axis=0)

def flatten(starts,sizes,subset):
    length=sizes[subset]
    offset=np.cumsum(length)-length
    order=np.arange(length.sum())+np.repeat(starts[subset]-offset,length)
    return order,offset,length

def learn(x,y,starts,sizes,roles,held,epochs=84):
    rng=np.random.default_rng(SEED)
    net=Forecast(rng)
    base=np.flatnonzero(~held)
    hist=np.bincount(roles[starts[base]])
    weight=np.sqrt(hist.mean()/hist)
    for epoch in range(epochs):
        if epoch in (54,74): net.lr*=.36
        for subset in np.array_split(rng.permutation(base),max(2,len(base)//90)):
            ix,offset,length=flatten(starts,sizes,subset)
            # Alongside the absolute fit, emphasize differences between
            # alternatives for the same squad at the exact same instant.
            err=net.forward(x[ix])-y[ix]
            delta=err+2.4*centered(err,offset,length)
            grad=delta*weight[roles[ix],None]/len(ix)
            net.backward(grad)
    return net

def validate(net,x,y,m,starts,sizes,roles,held,guards,release=False):
    ix,offset,length=flatten(starts,sizes,np.flatnonzero(held))
    forecast=net.forward(x[ix])
    prediction=objective(forecast,roles[ix])
    observed=objective(y[ix],roles[ix])
    err=forecast-y[ix]
    def metrics(at):
        return dict(utility=float(observed[at].mean()),exposed=float(m[ix[at],0].mean()),
                    loss=float(m[ix[at],4].mean()),progress=float(m[ix[at],6].mean()),
                    contribution=float(y[ix[at],3].mean()))
    picks=[]
    maximum=[]
    for j,n in zip(offset,length):
        top=prediction[j]+(.05 if release else .025)
        pick=j
        for i in range(j+1,j+n):
            a,b=guards[ix[j]],guards[ix[i]]
            if b[20]<a[20] or b[27]>max(.53,a[27]): continue
            if release:
                role=roles[ix[i]]
                if b[12]>a[12]+.05 or b[14]>a[14]+.05: continue
                if b[12]>=a[12] and b[14]>=a[14] and b[15]<=a[15]: continue
                if role in [1,2] and a[24]>0. and b[24]==0.: continue
                if role==3 and b[17]<a[17]: continue
                if b[19]<a[19] and b[12]>=a[12]: continue
            elif b[12]>a[12]+.22 and b[14]>=a[14]: continue
            if prediction[i]>top: top,pick=prediction[i],i
        picks.append(pick)
        maximum.append(j+int(observed[j:j+n].argmax()))
    changed=np.array(picks)!=offset
    return dict(mse=dict(zip(LABELS,((err**2).mean(0)).tolist())),
                paired_mse=dict(zip(LABELS,((centered(err,offset,length)**2).mean(0)).tolist())),
                straight=metrics(offset),picked=metrics(picks),oracle=metrics(maximum),changes=int(changed.sum()),
                role_utilities=[float((observed[picks]-observed[offset])[roles[ix[offset]]==role].mean()) for role in range(6)])

def train():
    x,y,m,starts,sizes,roles,held=data()
    report=dict(scenes=len(held),outcomes=len(x),held=int(held.sum()),held_actions=int(sizes[held].sum()),
                roles=np.bincount(roles[starts]).tolist(),std=x.std(0).tolist(),experiments={})
    print('paired scenes',len(held),'held',held.sum(),'outcomes',len(x),report['roles'],flush=True)
    for name,mask in [('all',[]),('endpoints',list(range(12,21))+[26,31]),
                      ('no_support',[19,20,26,27]),('no_sight',[12,13,14,17,18,22,23,25,31])]:
        a=x.copy()
        a[:,mask]=0.
        net=learn(a,y,starts,sizes,roles,held)
        r=validate(net,a,y,m,starts,sizes,roles,held,x)
        report['experiments'][name]=r
        print(name,'risk',round(r['mse']['risk'],5),'paired',round(r['paired_mse']['risk'],5),
              'utility',round(r['straight']['utility'],4),round(r['picked']['utility'],4),r['changes'],flush=True)
        if name=='all':
            model=dict(schema='approach1',gain=1.,seed=SEED,heads=LABELS,layers=net.model(84)['layers'])
            write(HERE/'forecast.json',model)
            examples=a[starts[held][:24]]
            write(HERE/'parity.json',dict(x=examples.tolist(),y=net.forward(examples).tolist()))
            write(HERE/'fit.json',report)
    write(HERE/'fit.json',report)

if __name__=='__main__': train()
