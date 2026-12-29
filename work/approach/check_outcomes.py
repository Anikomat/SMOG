"""A fresh paired evaluation on independently seeded Godot encounters.

This measures forecasts and local alternatives. It does not measure the
full policy with its formation network, supply, capture and timing constraints.
"""
from fit import *
import hashlib

def load_model():
    p=ROOT/'godot/assets/approach.json'
    assert p.read_bytes()==(HERE/'forecast.json').read_bytes()
    raw=read(p)
    net=Forecast(np.random.default_rng(0))
    assert raw['schema']=='approach1' and raw['gain']==1.
    for i,layer in enumerate(raw['layers']):
        net.params[2*i][:]=np.array(layer['w']).reshape(net.params[2*i].shape)
        net.params[2*i+1][:]=np.array(layer['b'])
    return net,hashlib.sha256(p.read_bytes()).hexdigest()

def test():
    net,digest=load_model()
    x,y,m,s,n,k,held=data()
    a,b,metrics,ix,length,roles,unused=data('data2400.json')
    test_cases=np.ones_like(unused)
    ids=lambda f:{r[1] for r in read(HERE/f)['rows']}
    assert ids('data0.json').isdisjoint(ids('data2400.json'))
    r=validate(net,x,y,m,s,n,k,held,x,True)
    out=dict(digest=digest,held=r,scenes=len(ix),actions=len(a),roles=np.bincount(roles[ix]).tolist(),experiments={})
    for name,mask in [('all',[]),('endpoints',list(range(12,21))+[26,31]),
                      ('no_support',[19,20,26,27]),('no_sight',[12,13,14,17,18,22,23,25,31])]:
        h=a.copy()
        h[:,mask]=0.
        if name=='all': model=net
        else:
            train_x=x.copy()
            train_x[:,mask]=0.
            model=learn(train_x,y,s,n,k,held)
        values=validate(model,h,b,metrics,ix,length,roles,test_cases,a,True)
        out['experiments'][name]=values
        print(name,'risk mse',round(values['mse']['risk'],5),'paired',round(values['paired_mse']['risk'],5),'swaps',values['changes'],flush=True)
    write(HERE/'unseen.json',out)

if __name__=='__main__': test()
