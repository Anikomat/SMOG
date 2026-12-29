"""Verify installed model, matched sampling and deterministic independent replays."""
from lab import *
import re

def sha(file):
    return hashlib.sha256(file.read_bytes()).hexdigest()

def signature():
    h=hashlib.sha256()
    root=ROOT/'godot'
    for pattern in ('sim/*.gd','assets/*.json','assets/winter/*/map.json'):
        for p in sorted(root.glob(pattern)):
            h.update(p.relative_to(root).as_posix().encode())
            h.update(p.read_bytes().replace(b'\r\n',b'\n'))
    return h.hexdigest()

def load(key):
    return read(HERE/'runs'/key/'report.json')

def verify_source(key):
    rpt=load(key)
    rows=rpt['rows']
    for i,r in enumerate(rows):
        p=HERE/'runs'/key/str(i)
        assert read(p/'output.json')==r, (key,i)
        assert 'ERROR' not in (p/'godot.log').read_text('utf-8'),(key,i)
        if rpt['variant']=='active':
            job=read(p/'input.json')
            assert job['variant']=='active' and 'model_path' not in job
        if 'winner' in r:
            assert r['winner'] in [0,1] and r['minCash']>=0
            assert all(s['ledger']<=.01 for s in r['stats'])
    return rows

def compare(r,expected):
    return [k for k in expected if k!='us' and expected[k]!=r.get(k,'missing')]

def replay():
    digest=signature()
    assert sha(HERE/'forecast.json')==sha(ROOT/'godot/assets/approach.json')==read(HERE/'unseen.json')['digest']
    rows={k:verify_source(k) for k in ['oldFinal','newFinal','long6','new16','final16']}
    assert len(rows['newFinal'])==len(rows['oldFinal'])==32
    assert len(rows['final16'])==len(rows['new16'])==16 and len(rows['long6'])==8
    assert all((a['map'],a['seed'])==(b['map'],b['seed']) for a,b in zip(rows['newFinal'],rows['oldFinal']))
    assert {(r['map'],r['seed']) for r in rows['newFinal']}.isdisjoint({(r['map'],r['seed']) for r in load('new32')['rows']})
    checks=[]
    for i in range(4):
        checks.append(('oldFinal',i,'base'))
    for i in range(32):
        checks.append(('newFinal',i,'active'))
    jobs=[dict(read(HERE/'runs'/key/str(i)/'input.json'),variant=variant) for key,i,variant in checks]
    measured=batch('replay/field',jobs,'approach_audit',8)
    for actual,(key,i,variant) in zip(measured,checks):
        diff=compare(actual,rows[key][i])
        assert not diff,(key,i,diff)
    print('Matched 32 installed versus frozen fields and 4 reference deployments',flush=True)
    checkpoints=[(key,i) for key in ['long6','new16','final16'] for i in range(len(rows[key]))]
    jobs=[]
    for key,i in checkpoints:
        job=read(HERE/'runs'/key/str(i)/'input.json')
        job.update(variant='active',ticks=1500)
        job.pop('model_path',None)
        jobs.append(job)
    repeats=batch('replay/duel',jobs,'approach_match',8)
    for row,(key,i) in zip(repeats,checkpoints):
        expected=rows[key][i]['checkpoints'][0]
        assert row['tick']==1500 and row['checkpoints'][0]==expected,(key,i,row['checkpoints'][0],expected)
    print('All 40 five-minute checkpoints reproduced',flush=True)
    assert digest==signature()
    receipt=dict(signature=digest,model=sha(ROOT/'godot/assets/approach.json'),fields=len(measured),
        matched=len(checkpoints),games=40,sets={k:sha(HERE/'runs'/k/'report.json') for k in rows})
    write(HERE/'verified.json',receipt)

if __name__=='__main__': replay()
