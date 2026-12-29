"""Replay the locked evaluation after adjusting the simulation's CPU cost."""
from confirm import *
from profile_sim import STORE
from hashlib import sha256
PRIOR=STORE/'prior'

def rerun(count):
    jobs=cases(False,8000,1,args['both_sides_seed'],'live')[::2]
    for r in jobs: r['team']=2
    work=[('release',i,v,False) for i,v in enumerate(deploy)]
    work.extend(('both',i,v,False) for i,v in enumerate(jobs))
    work.extend(('reproduce',i,deploy[i],False) for i in (4,5))
    longest=[1,3,0,2,8,9,10,11,16,17,18,19,12,13,4,5,20,21,6,7,14,15]
    batch(run,[work[i] for i in longest],count)
    main=aggregate([read(HERE/f'runs/release/{i}/result.json') for i in range(16)])
    both=[read(HERE/f'runs/both/{i}/result.json') for i in range(4)]
    assert main['stats']['complete']==16
    assert all(min(v['inferences'])>0 and min(map(sum,v['orders']))>0 for v in both)
    assert all(read(HERE/f'runs/reproduce/{i}/result.json')==main['rows'][i] for i in (4,5))
    for key,rows in [('release',main),('both',both)]:
        write(HERE/f'runs/{key}/report.json',rows)
    compare()

def compare():
    changes={}
    for key in ('release','both'):
        original=read(PRIOR/f'runs/{key}/report.json')
        after=read(HERE/f'runs/{key}/report.json')
        if key=='release':original,after=original['rows'],after['rows']
        assert len(after)==len(original)
        changes[key]=[i for i,(p,q) in enumerate(zip(original,after)) if p!=q]
    print('full records differing from previous simulation',changes)
    write(STORE/'whole_games.json',dict(differences=changes,complete=20,exact_new_replays=[4,5]))
    s=read(HERE/'runs/release/report.json')['stats']
    print('results',s['wins'],s['vp'],s['loss'],s['ahead'],s['orders'],s['rolling'])

if __name__=='__main__':
    if len(sys.argv)>1:rerun(int(sys.argv[1]))
    else:compare()
