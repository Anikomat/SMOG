"""Replay the independent sample using actual game features, no forced choices."""
from run import *
from fit import prepare,choose,decode,predict,stats,np
def evaluate(i,keys):
    d=HERE/'replay'/str(i)
    write(d/'keys.json',[[int(k)] for k in keys])
    sec,_=engine('replay_'+str(i),'fire_replay',[(d/'keys.json').as_posix(),(d/'result.json').as_posix()])
    return i,len(keys),sec
if __name__=='__main__':
    data=prepare('test')
    x,y,mask,acts,role,seeds=data
    model=read(GAME/'assets/mobile_fire.json')
    fitted=choose(predict(decode(model),x)[0],mask,model['margin'])
    jobs=list(enumerate(np.array_split(seeds,6)))
    batch(evaluate,jobs,len(jobs))
    live=[row for i,_ in jobs for row in read(HERE/'replay'/str(i)/'result.json')]
    assert len(live)==len(x) and [v[0] for v in live]==list(seeds)
    actions=np.array([v[1] for v in live],int)
    measured=np.array([v[2] for v in live],float)
    reference=acts[np.arange(len(actions)),actions]
    assert np.allclose(measured,reference,rtol=0,atol=1e-6),np.nonzero((measured!=reference).any(axis=1))
    changes=int(np.count_nonzero(actions!=fitted))
    r=stats(data,actions)
    r.update(discrepancies=changes,replayed=len(live),outcomes_equal=True)
    write(HERE/'replay.json',r)
    print('ACTUAL',len(live),'decisions differing',changes,'hits',r['hits'],'travel',r['travel'],'actions',r['actions'])
