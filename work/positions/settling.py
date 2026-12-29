"""Check the last two settling steps without changing the frozen network."""
import lab
from lab import *
from fit import Data,decode,evaluate
from duel import *
from shutil import copyfile
import numpy as np

def collect_side(split,first,n,model):
    name=f'brake_{split}_{first}'
    f=HERE/'stop'/split/(str(first)+'.json')
    f.parent.mkdir(parents=True,exist_ok=True)
    sec,_=engine(name,'site_drill',[f,first,n,model])
    return first,len(read(f)),sec

def compare(split,workers=4):
    lab.GAME=HERE/'brakes'
    lab.SPLITS['test']=(24870000,9900)
    frozen=HERE/'frozen.json'
    work=jobs(split,frozen)
    batch(collect_side,work,workers)
    d=Data(split)
    model=read(frozen)
    index=d.pick(evaluate(decode(model),d.x)[0],model['margins'])
    old=np.where((index>=0)[:,None],d.act[index],d.base)
    scenes=[s for k,key,_,_ in work for s in read(HERE/'stop'/split/(str(key)+'.json'))]
    assert list(d.seeds)==[a[0] for a in scenes]
    actions=np.array([a[1] for a in scenes])
    assert np.all(np.where(actions<0,-1,d.starts+actions)==index)
    new=np.array([a[2] for a in scenes])
    diffs=np.max(abs(old-new),axis=1)>1.e-5
    assert not np.any(diffs & ((index<0)|(d.role<2)|(d.x[index,9]==0)))
    r=dict(identical=int((~diffs).sum()),changed=int(diffs.sum()),armed=int((index>=0).sum()),total=len(old),
           deltas=(new[diffs].mean(0)-old[diffs].mean(0)).tolist() if diffs.any() else [],
           changed_keys=d.seeds[diffs].tolist())
    write(HERE/'stop'/(split+'.json'),r)
    print('changed',r['changed'],r['total'],'deltas',np.round(r['deltas'],5))

if __name__=='__main__':
    if sys.argv[1]=='arena':
        lab.GAME=HERE/'brakes'
        execute('stop_'+sys.argv[2],True,4,cases(True,1400,3,int(sys.argv[3]),'live'))
    else: compare(sys.argv[1])
