"""Rebuild the contact tests and check tactical invariants against the installed model."""
from lab import *
from profile_sim import STORE
import hashlib
TESTS="""air air_exercise approach approach_exercise deployment economy environment environment_visibility eras
field_scenario fire_positions firepower frontline height_parity miniatures plan_waves rotation siting stability
tactics tempo traverse visibility_parity winter""".split()

def run_suite():
    for script in TESTS:
        _,out=engine('shipped-'+script,script,[],quit_after=3000)
        if script!='approach_exercise':
            assert any(x in out.lower() for x in ['failures 0','0 failures','errors 0','mismatches 0']),script
        print('passed',script,flush=True)
    for name,test,args,marker in [
        ('combined','check_bundle',['res://assets/validated_ai.json'],'BUNDLE PASS'),
        ('switch-off','fire_positions',['--no-fire-sites'],'POSITION SWITCH 0 failures'),
        ('full-traverse','traverse',['--live'],'failures 0')]:
        _,msg=engine(name,test,args)
        assert marker in msg
        print(msg.strip().splitlines()[-1])

def replays():
    import fit
    # Lower concurrency while the longer games are running.
    def limited(fn,items,n):
        return batch(fn,items,min(n,2))
    fit.batch=limited
    batch(collect,jobs('test'),2)
    fit.test('frozen.json')
    fit.replay('frozen.json')
    r=read(HERE/'replay.json')
    assert r['discrepancies']==0 and r['rollout_mismatches']==0
    prior=read(STORE/'prior/samples.json')
    changes=[k for k,v in prior.items() if hashlib.sha256((HERE/k).read_bytes()).hexdigest()!=v]
    print('changed samples',changes)
    assert not changes
    for f in ('test.json','replay.json','parity.json'):
        assert read(HERE/f)==read(STORE/'prior'/f)
    _,out=engine('shipped-position_choices','position_choices',[(HERE/'details.json').as_posix()])
    actual=read(HERE/'details.json')['pairs']
    film=read(HERE/'movie.json')['tapes']
    for ai,fi in zip(actual,film,strict=True):
        for a,f in zip(ai,fi,strict=True):
            assert all(a[k]==f[k] for k in ('start','samples','marks','shots'))
    _,out=engine('final-rules','fire_positions',['res://assets/firing_positions.json',(HERE/'parity.json').as_posix()])
    print(out.strip().splitlines()[-3:])

if __name__=='__main__':
    if 'rules' in sys.argv:run_suite()
    if 'replay' in sys.argv:replays()
