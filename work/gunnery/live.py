"""Replay two frozen results and verify normal, symmetric gameplay independently."""
from matches import *
from hashlib import sha256

def run_live():
    name="production"
    tour=HERE/'runs/tournament'
    assert (GAME/'assets/mobile_fire.json').read_bytes()==(HERE/'candidate.json').read_bytes()
    assert (GAME/'assets/validated_ai.json').read_bytes()==(HERE/'before/assets/validated_ai.json').read_bytes()
    cases=[]
    for i in [0,1]:
        j=read(tour/str(i)/'job.json')
        del j['path']
        cases.append((name,i,j))
    for i,m in enumerate(['valley','basin','west','lake']):
        j=dict(map=m,seed=19599521+i*307,team=0,both=True,ticks=8000,small=False,damaged=False,cash=2160,income=1,trace=True)
        cases.append((name,2+i,j))
    batch(trial,cases,6)
    rows=[read(HERE/'runs'/name/str(i)/'result.json') for _,i,_ in cases]
    paired=[rows[i]==read(tour/str(i)/'result.json') for i in [0,1]]
    assert all(a['winner']>=0 and min(a['calls'])>0 and min(a['choices'][0])>0 and min(a['choices'][1])>0 for a in rows[2:])
    print('Exact replays',paired,'both sides',[(a['map'],a['winner'],a['calls'],[s['vp'] for s in a['stats']]) for a in rows[2:]])
    write(HERE/'runs'/name/'report.json',dict(replays=paired,rows=rows))
    assert all(paired)
if __name__=="__main__": run_live()
