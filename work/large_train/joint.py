"""Paired evolution on native large Battle maps, with per-head evaluation guards."""
from worker import D,G,prepare,play
import json,os,time,sys
from copy import deepcopy
from concurrent.futures import ThreadPoolExecutor
os.environ['OPENBLAS_NUM_THREADS']='1'
import numpy as np
names='validated_ai air_policy formation_policy approach doctrine intent_policy firing_positions mobile_fire fire_selection rotation_net group_policy ground_pace'.split()
base={n:json.loads((G/'assets'/f'{n}.json').read_text(encoding='utf-8-sig')) for n in names}
base['support']={'weights':[2.,.9]}
parts=[]
def add(key,path,scale=.023,low=-90.,high=90.,integer=False):
    o=base
    for k in path:o=o[k]
    a=np.array(o,dtype=float)
    parts.append((key,path,a,scale,low,high,integer))
def network(key,path):
    for i in range(3):
        for f in ('w','b'):add(key,path+[i,f])
for k in ('mission','dispatch','mix','squad','command'):
    network(k,['validated_ai']+(['tactics'] if k in ('squad','command') else [])+[k])
for k,n in zip('approach doctrine intent fire_position mobile_fire rotation'.split(),'approach doctrine intent_policy firing_positions mobile_fire rotation_net'.split()):
    network(k,[n,'layers'])
add('air',['air_policy','weights'],.06,-8.,8.)
add('economy',['air_policy','economy','weights'],.06,-8.,8.)
add('formation',['formation_policy','weights'],.1,-12.,12.)
add('fire_selection',['fire_selection','weights'],[.16,.13,.09,.04,.08],[0.,0.,0.,.06,0.],[4.,2.,1.8,.48,1.1])
add('support',['support','weights'],[.35,.12],[1.2,.4],[3.5,.99])
lo=[[.38,65,8],[.82,40,15],[1.26,9,26],[.54,16,74],[.93,45,45],[1.28,80,12]]
hi=[[.76,94,14],[1.17,60,23],[2.,19,45],[.78,38,105],[1.07,70,69],[1.78,120,39]]
for i in range(6):
    for j in range(3):add('group_policy',['group_policy','rows',i,j],.14*(hi[i][j]-lo[i][j]),lo[i][j],hi[i][j],j>0)
bounds=dict(accel=(1.25,2.85),brake=(2.1,4.6),deadband=(.025,.195),release=(.55,2.8),follow=(.70,1.44),memory=(1.,5.),rejoin=(1.,6.),cautious=(.33,.53),bound=(.53,.74))
for k,(l,h) in bounds.items():add('ground_pace',['ground_pace','parameters',k],.13*(h-l),l,h)
keys=sorted(set(p[0] for p in parts))
idx=np.concatenate([np.full(p[2].size,keys.index(p[0])) for p in parts])
def unpack(v):
    obj=deepcopy(base)
    i=0
    for key,path,a,scale,l,h,integer in parts:
        val=np.clip(a+v[i:i+a.size].reshape(a.shape)*scale,l,h)
        o=obj
        for k in path[:-1]:o=o[k]
        o[path[-1]]=int(np.rint(val)) if integer else val.tolist()
        i+=a.size
    return obj
def scenario(s,variant=0,ticks=210):
    return ('four_lakes' if s%4 in [0,3] else 'moscow',s,ticks,variant)
def matches(pool,jobs):
    assert len(jobs)<=len(workers)
    tasks=[pool.submit(play,d,unpack(v),*args) for d,(v,args) in zip(workers,jobs)]
    return [t.result() for t in tasks]
def save(name,obj):
    (out/f'{name}.json').write_text(json.dumps(obj,indent=1))
if __name__=='__main__':
    out=D/'joint'
    out.mkdir(exist_ok=True)
    workers=[prepare(i) for i in range(6)]
    rng=np.random.default_rng(910327)
    v=np.zeros(idx.size)
    print('params',idx.size,'policies',keys,flush=True)
    start=time.time()
    with ThreadPoolExecutor(6) as pool:
        if 'eval' not in sys.argv:
            save('start',base)
            counts=dict.fromkeys(keys,0)
            for epoch in range(6):
                dirs=rng.standard_normal((3,len(v)))
                tasks=[]
                for j in range(3):
                    job=scenario(381000+epoch*3+j,int(j==2 and epoch%2==0))
                    for sign in (1,-1):tasks.append((v+sign*dirs[j],job))
                results=matches(pool,tasks)
                grad=np.zeros_like(v)
                for j,(p,n) in enumerate(zip(results[::2],results[1::2])):
                    active=np.array([p['hits'].get(k,0)+n['hits'].get(k,0) for k in keys])
                    for k,x in zip(keys,active):counts[k]+=int(x)
                    adv=np.clip((p['score']-n['score'])/22.,-1.,1.)
                    grad+=dirs[j]*adv*(active>0)[idx]
                v=np.clip(.97*v+.36*grad,-1.5,1.5)
                save(f'train{epoch}',results)
                save(f'candidate{epoch}',unpack(v))
                np.save(out/'last.npy',v)
                print(epoch,round(time.time()-start,1),[round(r['score'],2) for r in results],counts,flush=True)
            assert min(counts.values())>0
            save('calls',counts)
        else:v=np.load(out/'last.npy')
        results=[]
        for i in range(4):
            tasks=[(vec,scenario(s,0,320)) for s in range(490000+i*3,490003+i*3) for vec in (np.zeros_like(v),v)]
            results+=matches(pool,tasks)
            save('validation',results)
            print('check',i,round(time.time()-start,1),[round(n['score']-p['score'],2) for p,n in zip(results[::2],results[1::2])],flush=True)
        for label,rows in [('base',results[::2]),('trained',results[1::2])]:
            print(label,{k:round(np.mean([r[k] for r in rows]).item(),2) for k in ('score','advance','reinforcement','air','flags','own','enemy')},flush=True)
