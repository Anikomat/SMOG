"""Fit a small per-shot return model from paired Godot outcomes, no online learning."""
from run import dataset,HERE,read,write,SPLITS
import math,sys,copy,hashlib
import numpy as np
CATEGORIES=['infantry','mechanized','tank','scout']
WEAPONS=['rifle','mg','auto','main','rocket','guided']
# Costs in expected effective hits, per extra tick of delay and lost travel.
TIME=np.array([.024,.021,.020,.036])
DIST=np.array([.044,.054,.046,.098])
FEATURES=['foot','mech','tank','scout','rifle','mg','auto','gun','rocket','missile',
          'pitch_damping','yaw_damping','speed','bounce','yaw','sight','retention','range','target_motion',
          'health','under_fire','ammo','remaining','column','cycle','matchup','still_accuracy',
          'roughness','alignment','cover','lag_or_heavy','soft']
def prepare(part):
    rows=dataset(part)
    x=np.array([r[1] for r in rows],np.float64)
    acts=np.zeros((len(x),3,6))
    for i,row in enumerate(rows): acts[i,:len(row[2])]=row[2]
    assert x.shape==(len(rows),32) and np.isfinite(x).all()
    assert (acts[:,0,5]==1).all() and (acts[:,0,0]==0).all() and np.all(x[:,:4].sum(1)==1) and np.all(x[:,4:10].sum(1)==1)
    role=x[:,:4].argmax(1)
    mask=np.ones((len(x),2))
    mask[:,1]=1-x[:,23]
    time,chance,hit,retention,travel,spent=acts.transpose(2,0,1)
    # Realized hits share a random draw per starting situation. Use the engine's
    # probability too, reducing variance on small weapon families. A lost firing
    # window scores zero hit probability and pays its elapsed time.
    delivery=(.88*chance+.12*hit)*(.86+.18*x[:,25,None]+.17*x[:,8:10].sum(1,keepdims=True))
    delay=TIME[role]+.029*x[:,20]+.018*x[:,23]+.016*(1-x[:,19])-.006*x[:,29]
    progress=DIST[role]+.047*x[:,23]+.018*x[:,30]*(role==0)
    ammo=.014+.063*x[:,8:10].sum(1)+.013*(1-x[:,21])
    score=delivery-delay[:,None]*time+progress[:,None]*travel-ammo[:,None]*spent
    y=(score[:,1:]-score[:,:1])*mask
    return x,y,mask,acts,role,np.array([r[0] for r in rows])

def predict(net,x):
    h=np.tanh(x@net[0]+net[1])
    z=np.tanh(h@net[2]+net[3])
    return z@net[4]+net[5],h,z

def choose(pred,mask,margin):
    return np.c_[np.full(len(pred),float(margin)),np.where(mask>0,pred,-10)].argmax(1)

def stats(data,a):
    x,y,mask,acts,role,ids=data
    picks=np.arange(len(a))
    arm=acts[picks,a]
    assert np.all(a[x[:,23]>0]!=2)
    base=acts[:,0]
    delta=np.c_[np.zeros(len(y)),y][picks,a]
    gain=arm[:,2]-base[:,2]
    se=float(gain.std(ddof=1)/math.sqrt(len(gain)))
    def pack(use):
        if use.sum()==0: return {}
        n=int(use.sum())
        chosen=arm[use]; plain=base[use]
        return dict(n=n,actions=np.bincount(a[use],minlength=3).tolist(),
            base=float(plain[:,2].mean()),hits=float(chosen[:,2].mean()),
            p0=float(plain[:,1].mean()),p=float(chosen[:,1].mean()),
            shots=int(chosen[:,5].sum()),delay=float(chosen[:,0].mean()*.2),
            travel=float(chosen[:,4].sum()/max(1,plain[:,4].sum())),utility=float(delta[use].mean()))
    report=pack(np.ones(len(x),dtype=bool))
    report['paired_hit_interval']=[float(gain.mean()-1.96*se),float(gain.mean()+1.96*se)]
    report['by_role']={k:pack(role==i) for i,k in enumerate(CATEGORIES)}
    report['by_weapon']={k:pack(x[:,i+4]>.5) for i,k in enumerate(WEAPONS)}
    report['by_order']={k:pack(x[:,23]==i) for i,k in enumerate(['advance','column'])}
    report['by_stabilizer']={k:pack(m) for k,m in [('dual',x[:,11]>0),('vertical',(x[:,10]>0)&(x[:,11]==0)),('none',(role>0)&(x[:,10]==0)&(x[:,9]==0))]}
    return report

def encode(net,margin,epoch):
    return dict(schema='fire_pace1',run='motion-01',shape=[32,16,12,2],features=FEATURES,
        margin=margin,epoch=epoch,layers=[dict(w=net[i].T.round(8).ravel().tolist(),b=net[i+1].round(8).tolist()) for i in (0,2,4)])

def decode(model):
    return [np.array(m[k]).reshape((-1,len(m['b']))) if k=='b' else np.array(m[k]).reshape((len(m['b']),-1)).T for m in model['layers'] for k in ('w','b')]

def fit(seed=2026122905, *, utility_only=False):
    training=prepare('train')
    dev=prepare('dev')
    x,y,mask,acts,role,ids=training
    rng=np.random.default_rng(seed)
    layers=[]
    for left,right in [(32,16),(16,12),(12,2)]:
        layers.extend([rng.normal(size=(left,right))*np.sqrt(2/(left+right))*(.12 if right==2 else 1.),np.zeros(right)])
    wm=[np.zeros_like(w) for w in layers]; wv=copy.deepcopy(wm)
    t=0; hist=[]; top=-1e6
    # Slightly upweight the less common roles. Mask infeasible actions.
    weights=(len(role)/(4*np.bincount(role)[role]))**.55
    for epoch in range(1,97):
        ids=rng.permutation(len(x))
        lr=.00035+.0024*(.5+.5*math.cos(math.pi*epoch/96))
        for j in range(0,len(x),256):
            sub=ids[j:j+256]
            pred,h,z=predict(layers,x[sub])
            dy=np.clip(pred-y[sub],-.19,.19)*mask[sub]*weights[sub,None]/len(sub)
            dz=(dy@layers[4].T)*(1-z*z)
            dh=(dz@layers[2].T)*(1-h*h)
            gradients=[x[sub].T@dh,dh.sum(0),h.T@dz,dz.sum(0),z.T@dy,dy.sum(0)]
            t+=1
            for k,g in enumerate(gradients):
                wm[k]=.9*wm[k]+.1*g
                wv[k]=.999*wv[k]+.001*g*g
                layers[k]-=lr*(wm[k]/(1-.9**t)/(np.sqrt(wv[k]/(1-.999**t))+1e-8)+.0003*layers[k])
        if epoch%4: continue
        pred=predict(layers,dev[0])[0]
        for margin in (.008,.022,.04,.055,.075,.095,.12):
            cur=stats(dev,choose(pred,dev[2],margin))
            # Utility already charges for lost progress. For a second training
            # pass, keep the hard travel/shot gates without a duplicate charge.
            fitness=cur['utility'] if utility_only else cur['utility']-.12*(1-cur['travel'])-.15*(1-cur['shots']/cur['n'])
            hist.append(dict(epoch=epoch,margin=margin,utility=cur['utility'],travel=cur['travel'],shots=cur['shots'],fitness=fitness))
            if cur['travel']>=.85 and cur['shots']>=cur['n']*.97 and cur['by_order']['column']['travel']>=.94 and fitness>top:
                top=fitness
                candidate=encode(layers,margin,epoch)
                valid=cur
                print('epoch',epoch,'margin',margin,'dev',round(fitness,5),cur['actions'],'travel',round(cur['travel'],4))
    assert top>0,top
    write(HERE/'candidate.json',candidate)
    write(HERE/'fit.json',dict(train=len(x),seed=seed,epochs=96,selected=candidate['epoch'],dev=valid,history=hist))
    print('selected',candidate['epoch'],'cost',candidate['margin'],'utility',round(valid['utility'],4))
def verify():
    model=read(HERE/'candidate.json')
    net=decode(model)
    data=prepare('test')
    pred=predict(net,data[0])[0]
    a=choose(pred,data[2],model['margin'])
    report=stats(data,a)
    report['model']=model['run']
    report['always_slow']=stats(data,np.ones(len(a),dtype=int))
    report['stop_if_allowed']=stats(data,np.where(data[0][:,23]==0,2,0))
    write(HERE/'test.json',report)
    sample=np.arange(0,len(a),7)
    write(HERE/'prediction.json',[[data[0][j].tolist(),pred[j].tolist(),int(a[j])] for j in sample])
    for key in ['n','actions','base','hits','p0','p','shots','delay','travel','utility','paired_hit_interval']:
        print(key,report[key])
    assert report['utility']>0 and report['travel']>=.82 and report['paired_hit_interval'][0]>0
if __name__=='__main__':
    if 'verify' in sys.argv: verify()
    else: fit()
