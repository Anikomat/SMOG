"""Fit on actions sampled uniformly in Godot. No future inputs in the network."""
from bench import *
sys.path.insert(0,str(ROOT/'work/neural'))
from train import Network,np
RNG=np.random.default_rng(272918)
landing='--landing' in sys.argv
OUT=HERE/'arrival' if landing else HERE
OUT.mkdir(exist_ok=True)
class Site(Network):
    def __init__(self):
        self.lr=.004
        self.step=0
        self.params=[]
        for a,b in [(24,12),(12,8),(8,1)]:
            self.params.extend([RNG.normal(size=(b,a))*np.sqrt(2/(a+b)),np.zeros(b)])
        self.m=[np.zeros_like(x) for x in self.params]
        self.v=[np.zeros_like(x) for x in self.params]

def observations():
    items=[]
    # Hold out entire battles, two cases per map from each drill type.
    for case in range(128 if landing else 64):
        i=case%64
        folder='landings' if case>=64 else 'collect'
        split='test' if i in [*range(32,40),*range(56,64)] else 'train'
        for role,options,prior,choice,outcome in read(HERE/f'{folder}/{i}/out.json')['rows']:
            items.append((role,options[choice],outcome,split=='test'))
    roles,x,m,held=map(np.asarray,zip(*items))
    assert np.all(np.isfinite(x)) and x.shape[1]==24 and np.all(roles==x[:,:6].argmax(axis=1))
    seen,exposed,fire,covered,danger,steps,gain,harm,spot,service,advance,dead=m.T
    # Measurements during the next planning interval. Don't pay for hiding
    # if the group gives up its task or for a shot with no combat value.
    def role(*v): return np.array(v)[roles]
    scout=roles==3
    rear=roles>=4
    risk=role(.68,.78,.76,.75,1.35,1.55)
    useful=role(1.,.88,.94,.36,.82,0.)
    result=(np.clip(advance,-1,1)*role(.36,.33,.30,.32,.24,.27)
           + np.minimum(gain,1.4)*useful + (.2*fire-.13*danger)/steps
           - (.68*exposed+.15*seen)*risk/steps - risk*np.minimum(harm,1.2)-.4*dead
           +.22*covered/steps + np.minimum(1,spot)*np.where(scout,.85,.14)
           +np.minimum(1,service)*np.where(roles==5,1.,0.))
    # Prior on local terrain/weapon suitability, using only legal observations.
    hp,stock,under,woods,urban,mask,spot_risk,threat,observe,lane,quality,distance,crowd,helpful,progress,linked,column,speed=x[:,6:].T
    screen=role(.65,.52,.40,.64,.62,.7)
    value=((woods+urban)*screen*(.75+.42*under+.25*(1-hp))
        +mask*np.where(rear,.54,.09) - risk*(.43*spot_risk+.47*threat)*(1.24-.24*stock)
        +observe*np.where(scout,.94,.09)
        +(lane*.38+quality*.53)*role(1.,1.05,1.11,.43,.03,0.)
        +distance*role(.07,.13,.19,.22,.38,.42)
        -.88*crowd+.19*helpful+.16*speed+.29*linked+(.48+.42*column)*progress)
    if landing:
        # Cover remains useful over multiple reloads at a fixed firing site.
        value+=(woods+urban)*.44 + mask*np.where(rear,.24,.07) - .26*spot_risk*risk
    target=.57*value+.43*result
    return roles,x,target,held,result,exposed/steps

def fit(x,y,roles,held):
    net=Site()
    train=np.flatnonzero(~held)
    counts=np.bincount(roles[train])
    weight=np.minimum(2.,np.sqrt(counts.mean()/counts[roles]))
    weight/=weight[train].mean()
    for epoch in range(70):
        if epoch==48: net.lr*=.35
        for idx in np.array_split(RNG.permutation(train),32):
            d=net.forward(x[idx]).ravel()-y[idx]
            net.backward((d.clip(-1.,1.)*weight[idx]/len(idx))[:,None])
    return net

if __name__=='__main__':
    roles,x,y,held,result,exposed=observations()
    report={'train':int(sum(~held)),'held':int(sum(held)),'counts':np.bincount(roles[~held]).tolist(),
            'test_counts':np.bincount(roles[held]).tolist(),'seed':272918,'ablation':{}}
    # The diagnostic predicts observed exposure alone, independently of the
    # shaped reward. Compare equal networks, reset the training seed each run.
    for label,mask in [('full',[]),('no_sight',[11,12,13,14]),('no_range',[15,16,17]),('no_cover',[9,10]),
                       ('basic',list(range(9,20)))]:
        RNG=np.random.default_rng(272918)
        data=x.copy()
        data[:,mask]=0
        net=fit(data,y,roles,held)
        err=net.forward(data[held]).ravel()-y[held]
        if label=='full':
            model=dict(schema='siting1',scope='landing' if landing else 'lane',strength=.85,layers=net.model(70)['layers'])
            write(OUT/'siting.json',model)
            tests=x[held][:12]
            write(OUT/'inference.json',dict(inputs=tests.tolist(),output=net.forward(tests).ravel().tolist()))
        diagnostic=fit(data,exposed,roles,held)
        pred=diagnostic.forward(data[held]).ravel().clip(0.,1.)
        report['ablation'][label]=dict(mae=float(np.abs(err).mean()),exposure_mse=float(((pred-exposed[held])**2).mean()))
    report['constant_mse']=float(((exposed[~held].mean()-exposed[held])**2).mean())
    write(OUT/'fit.json',report)
    print(report)
