"""Reproduce the selected checkpoint without using any holdout results."""
from lab import *
from fit import Data, decode, evaluate
from calibrate import POLICIES
import hashlib
def freeze():
    model=read(HERE/'candidate.json')
    name='selective'
    assert model['run']=='position-03' and model['epoch']==76
    model['margins']=POLICIES[name][1]
    selection=read(HERE/(name+'.json'))
    assert all(v==selection[k] for k,v in model.items() if k!='run')
    d=Data('dev')
    v=evaluate(decode(model),d.x)[0]
    dev=d.score(d.pick(v,model['margins']))
    a=read(HERE/'runs/develop_selective/report.json')['stats']
    assert a['complete']==8
    write(HERE/'frozen.json',model)
    sha=hashlib.sha256((HERE/'frozen.json').read_bytes()).hexdigest()
    write(HERE/'selection.json',dict(sha256=sha,dev=dev,run=model['run'],epoch=model['epoch'],cut=model['margins'],
        variant=name,training=read(HERE/'fit.json')['train'],confirmation=dict(match_seed=28618533,per_map=3),
        final=dict(game_seed=31557101,per_map=2,direct_opponents='previous-control',both_sides_seed=34012777,drills=30910000)))
    print('fixed',model['epoch'],sha,model['margins'])
if __name__=='__main__': freeze()
