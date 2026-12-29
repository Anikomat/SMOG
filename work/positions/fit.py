"""Paired action-value regression in the game simulator. No external data."""
from lab import *
import numpy as np, re
from statistics import mean
NAMES=['mg','at','mechanized','tank','scout']
ARCH=[44,16,8,1]
FEATURES=json.loads((GAME/'sim/fire_position.gd').read_text(encoding='utf8').split('const FEATURES:=',1)[1].split('var enabled',1)[0])
assert len(FEATURES)==ARCH[0]
# Costs in effective hits over the 3 second trial. Preserve movement through
# a column. Foot operators receive extra credit for retaining cover and ammo.
MARCH=np.array([.14,.135,.24,.27,.405])
COVER=np.array([.34,.4,.31,.30,.36])
DELAY=np.array([.008,.007,.009,.009,.013])
def returns(arms,role,column):
    shot,hit,ev,tick,steady,progress,lane,cover,risk,hplost,dead,arrived,offensive,incoming,damage,speed=arms.T
    impact=.86*ev+.14*hit+.10*np.minimum(1.,offensive-ev)+.09*damage
    credit=(1.+.13*(role==1))*impact+np.minimum(1.35,progress)*(MARCH[role]+.28*column)+COVER[role]*cover+.052*lane
    price=.56*hplost+.21*dead+.065*np.minimum(incoming,2)+.14*risk+DELAY[role]*tick
    return credit-price
class Data:
    def __init__(self,split):
        rows=dataset(split)
        self.seeds=np.array([r[0] for r in rows])
        self.role=np.array([r[1] for r in rows],int)
        self.column=np.array([r[5] for r in rows],int)
        self.base=np.array([r[6] for r in rows],float)
        self.count=np.array([len(r[7]) for r in rows])
        self.index=np.repeat(np.arange(len(rows)),self.count)
        self.starts=np.cumsum(self.count)-self.count
        self.x=np.array([x for r in rows for x,y in r[7]],float)
        self.act=np.array([y for r in rows for x,y in r[7]],float)
        self.channels=self.role[self.index]+(self.x[:,9]==0).astype(int)*3
        self.base_rew=returns(self.base,self.role,self.column)
        self.y=returns(self.act,self.role[self.index],self.column[self.index])-self.base_rew[self.index]
        assert self.x.shape[1]==44 and np.isfinite(self.x).all() and np.isfinite(self.y).all()
        assert np.all(self.x[:,10]==self.column[self.index]) and np.max(self.column[self.index]*self.x[:,9])==0
        assert np.all(self.x[np.arange(len(self.x)),self.role[self.index]]==1)
    def winners(self,v):
        highest=np.maximum.reduceat(v,self.starts)
        loc=np.arange(len(v))
        return np.minimum.reduceat(np.where(v>=highest[self.index],loc,len(v)),self.starts)
    def pick(self,pred,margins):
        adjusted=pred-np.asarray(margins)[self.channels]
        idx=self.winners(adjusted)
        return np.where(adjusted[idx]>0,idx,-1)
    def score(self,idx):
        use=idx>=0
        result=np.where(use[:,None],self.act[idx],self.base)
        delta=np.where(use,self.y[idx],0.)
        def stats(mask):
            original=self.base[mask]
            arm=result[mask]
            diff=arm[:,1]-original[:,1]
            mean_,ste=diff.mean(),1.96*diff.std(ddof=1)/np.sqrt(len(diff))
            def rates(a):
                return dict(shot=float(a[:,0].mean()),hits=float(a[:,1].mean()),expected=float(a[:,2].mean()),
                    seconds=float(.2*a[:,3].mean()),lane=float(a[:,6].mean()),cover=float(a[:,7].mean()),
                    exposed=float(a[:,8].mean()),wounds=float(a[:,9].mean()),progress=float(a[:,5].mean()),
                    spent=int(a[:,0].sum()))
            return dict(n=len(arm),chosen=int(sum(use&mask)),rolls=int(sum(use&mask&(self.x[idx,9]==0))),
                        reward=float(delta[mask].mean()),base=rates(original),new=rates(arm),
                        progress=float(arm[:,5].sum()/original[:,5].sum()),ci=[mean_-ste,mean_+ste])
        s=stats(np.ones(len(use),bool))
        s['roles']={name:stats(self.role==j) for j,name in enumerate(NAMES)}
        s['orders']={name:stats(self.column==j) for j,name in enumerate(['advance','column'])}
        role=self.role
        features=self.x[self.starts]
        s['conditions']={k:stats(q) for k,q in [('blocked',features[:,25]==0),('open',features[:,25]==1),
            ('dual',(role>=2)&(features[:,12]>0)),('unstable',(role>=2)&(features[:,12]==0)&(features[:,8]==0)),
            ('launchers',features[:,8]==1),('vertical',(features[:,11]>0)&(features[:,12]==0)),
            ('map_crops',self.seeds%7<3),('random_ground',self.seeds%7>=3)]}
        return s

def evaluate(net,x):
    a=np.tanh(x@net[0]+net[1]); b=np.tanh(a@net[2]+net[3])
    return (b@net[4]+net[5]).ravel(),a,b
def encode(net,gates,epoch):
    return dict(schema='fire_site1',run='position-03',shape=ARCH,features=FEATURES,margins=[float(x) for x in gates],epoch=epoch,
      layers=[dict(w=net[i].T.round(8).ravel().tolist(),b=net[i+1].round(8).ravel().tolist()) for i in (0,2,4)])
def decode(model):
    return [np.array(row[k]).reshape((-1,len(row['b']))) if k=='b' else np.array(row[k]).reshape((len(row['b']),-1)).T for row in model['layers'] for k in ('w','b')]

def gates(dev,pred):
    stop=dev.x[:,9]>0
    stationary=dev.winners(np.where(stop,pred,-99.))
    rolling=dev.winners(np.where(stop,-99.,pred))
    thresholds=[1.]*8
    for i in range(5):
        mask=dev.role==i
        a=dev.base[mask]
        st,ro=stationary[mask],rolling[mask]
        s=np.where(stop[st],pred[st],-99.)
        m=np.where(stop[ro],-99.,pred[ro])
        top=0.
        for h in [.035,.055,.075,.10,.13,.17,.21,.26,.34,.42,1.]:
            for q in ([.01,.02,.04,.07,.11,.16,.24,1.] if i>=2 else [1.]):
                ids=np.where(s-h>=m-q,st,ro)
                use=np.maximum(s-h,m-q)>0
                r=np.where(use[:,None],dev.act[ids],a)
                progress=r[:,5].sum()/max(.01,a[:,5].sum())
                accuracy=(r[:,2]-a[:,2]).mean()
                advantage=np.where(use,dev.y[ids],0.).mean()
                score=advantage+.20*accuracy-.5*max(0.,.985-progress)+.48*(r[:,7]-a[:,7]).mean()-.29*(r[:,8]-a[:,8]).mean()
                if progress<[.935,.94,.95,.955,.979][i] or accuracy<-.002: continue
                if score>top:
                    top=score; thresholds[i]=h
                    if i>=2: thresholds[i+3]=q
    return thresholds

def train():
    data=Data('train'); dev=Data('dev')
    seed=2026122909
    rng=np.random.default_rng(seed)
    net=[]
    for left,right in zip(ARCH,ARCH[1:]):
        net+=[rng.normal(size=(left,right))*np.sqrt(2/(left+right))*(.08 if right==1 else 1.),np.zeros((1,right))]
    wm=[np.zeros_like(a) for a in net];wv=[np.zeros_like(a) for a in net]
    x=data.x;y=data.y
    weight=(len(data.role)/5/np.bincount(data.role)[data.role[data.index]])**.55/np.sqrt(data.count[data.index])
    weight/=weight.mean()
    lr=.0023
    top=-1.e6; t=0; hist=[]
    for epoch in range(1,89):
        order=rng.permutation(len(x))
        step=lr*(1.-.83*(epoch/88.)**2)
        for start in range(0,len(x),300):
            i=order[start:start+300]
            pred,a,b=evaluate(net,x[i])
            dz=(np.clip(pred-y[i],-.78,.78)*weight[i])[:,None]/len(i)
            db=(dz@net[4].T)*(1.-b*b); da=(db@net[2].T)*(1.-a*a)
            grad=[x[i].T@da, da.sum(axis=0,keepdims=True),a.T@db,db.sum(axis=0,keepdims=True),b.T@dz,dz.sum(axis=0,keepdims=True)]
            t+=1
            for k,g in enumerate(grad):
                wm[k]=.9*wm[k]+.1*g
                wv[k]=.999*wv[k]+.001*g*g
                net[k]-=step*(wm[k]/(1-.9**t)/(np.sqrt(wv[k]/(1-.999**t))+1.e-8)+.0004*net[k])
        if epoch%4: continue
        v=evaluate(net,dev.x)[0]
        cut=gates(dev,v)
        s=dev.score(dev.pick(v,cut))
        fit=(s['reward']+.18*(s['new']['expected']-s['base']['expected'])-.35*max(0.,.98-s['progress'])
             +.25*(s['new']['cover']-s['base']['cover'])-.18*(s['new']['exposed']-s['base']['exposed']))
        hist.append(dict(epoch=epoch,threshold=cut,merit=fit,mae=float(np.mean(abs(v-dev.y))),n=s['chosen'],reward=s['reward'],travel=s['progress']))
        if fit>top and s['orders']['column']['progress']>.945 and s['progress']>.935:
            top=fit; chosen=encode(net,cut,epoch); best=s
            print(epoch,cut,'merit',round(top,4),'accuracy',round(s['new']['expected']-s['base']['expected'],3),'cover',round(s['new']['cover']-s['base']['cover'],3),'progress',round(s['progress'],4))
    assert top>0,top
    write(HERE/'candidate.json',chosen)
    write(HERE/'fit.json',dict(seed=seed,epochs=88,selected=chosen['epoch'],train=len(data.role),examples=len(x),dev=best,history=hist))
    print('selected epoch',chosen['epoch'],'actions',best['chosen'],'rolling',best['rolls'],'of',best['n'])

def test(file='candidate.json'):
    model=read(HERE/file)
    data=Data('test')
    pred=evaluate(decode(model),data.x)[0]
    idx=data.pick(pred,model['margins'])
    report=data.score(idx)
    report['checkpoint']=model['run']
    report['weights']=file
    report['cases']=len(data.role)
    report['candidate_count']=len(pred)
    report['max_possible']=data.score(data.pick(data.y,[0]*8))['reward']
    write(HERE/'test.json',report)
    write(HERE/'parity.json',[[data.x[i].tolist(),float(pred[i])] for i in range(0,len(pred),10)])
    summary(report)

def summary(report):
    for name,r in [('total',report),*report['roles'].items(),*report['orders'].items(),*report['conditions'].items()]:
        print(name,r['n'],r['chosen'],'roll',r['rolls'],'ev hit lane cover exposure injury',*(round(100*(r['new'][k]-r['base'][k]),2) for k in ['expected','hits','lane','cover','exposed','wounds']),'motion',round(r['progress'],3),'value',round(r['reward'],4))

def replay(file='candidate.json'):
    data=Data('test')
    model=read(HERE/file)
    pred=evaluate(decode(model),data.x)[0]
    idx=data.pick(pred,model['margins'])
    batch(collect,jobs('test',(HERE/file).as_posix()),7)
    measured=dataset('replay')
    assert [int(r[0]) for r in measured]==list(data.seeds)
    picks=np.array([int(r[1]) for r in measured])
    picks=np.where(picks<0,-1,data.starts+picks)
    outcomes=np.array([r[2] for r in measured])
    reference=np.where((picks>=0)[:,None],data.act[picks],data.base)
    mismatch=int((np.max(abs(outcomes-reference),axis=1)>1.e-5).sum())
    r=data.score(picks)
    r.update(discrepancies=int(sum(picks!=idx)),rollout_mismatches=mismatch)
    print('live decisions',len(picks),'off',r['discrepancies'],'mismatched outcomes',mismatch)
    write(HERE/'replay.json',r)
    assert mismatch==0 and r['discrepancies']<=2

if __name__=='__main__':
    if len(sys.argv)==1: train()
    elif sys.argv[1]=='test': test(*sys.argv[2:])
    elif sys.argv[1]=='replay': replay(*sys.argv[2:])
    else: raise ValueError(sys.argv)
