"""Final build tests on fresh starts. Keep pre-fix and release results separate."""
from duel import *
import hashlib
j=read(HERE/'selection.json')
assert hashlib.sha256((GAME/'assets/firing_positions.json').read_bytes()).hexdigest()==j['sha256']
args=j['final']
deploy=cases(False,8000,args['per_map'],args['game_seed'],'live')
def selfplay():
    jobs=cases(False,8000,1,args['both_sides_seed'],'live')[::2]
    for r in jobs: r['team']=2
    batch(run,[('both',i,job,False) for i,job in enumerate(jobs)],4)
    rows=[read(HERE/'runs/both'/str(i)/'result.json') for i in range(len(jobs))]
    assert all(r['run']==j['run'] and r['winner'] in (0,1) and min(r['inferences'])>0 and min(map(sum,r['orders']))>0 for r in rows)
    write(HERE/'runs/both/report.json',rows)
    print('both teams enabled',[(r['map'],r['tick'],[sum(v) for v in r['orders']]) for r in rows])
def redo(idx):
    batch(run,[('reproduce',i,deploy[i],False) for i in idx],len(idx))
    for i in idx:
        orig=read(HERE/'runs/release'/str(i)/'result.json')
        rep=read(HERE/'runs/reproduce'/str(i)/'result.json')
        assert orig==rep, [k for k in orig if orig[k]!=rep[k]]
        print('exact rerun',i,orig['seed'],orig['team'])
def heldout():
    s=execute('release',False,8,deploy)
    assert s['stats']['complete']==len(deploy)
    assert all(r['run']==j['run'] and r['inferences'][r['team']]>0 for r in s['rows'])
if __name__=='__main__':
    if 'both' in sys.argv: selfplay()
    if 'games' in sys.argv: heldout()
    if 'redo' in sys.argv: redo([4,5])
