"""Fresh seeds. Fixed-order placement test, plus autonomous mirror games."""
from bench import *
mean=statistics.mean
variant='reserved' if '--reserved' in sys.argv else 'arrival' if '--landing' in sys.argv else ''
BASE=HERE/variant
OFFSET={'reserved':570000,'arrival':230000,'':0}[variant]
PREFIX=variant+'/' if variant else ''
if variant=='reserved':
    BASE.mkdir(exist_ok=True)
    model=dict(read(HERE/'arrival/siting.json'),scope='reserved')
    if (BASE/'siting.json').exists():
        assert read(BASE/'siting.json')==model
    else:
        write(BASE/'siting.json',model)
def fixed():
    model=(BASE/'siting.json').as_posix()
    jobs=[dict(map=m,seed=9411300+OFFSET+91*j+i*83,ticks=1200) for j in range(4) for i,m in enumerate(MAPS)]
    with cf.ThreadPoolExecutor(max_workers=8) as pool:
        def simulate(item):
            i,j=item
            return worker(PREFIX+'fixed',i,dict(j,model=model if i%2 else '',mode='candidate' if i%2 else 'expanded'))
        rows=list(pool.map(simulate,enumerate(j for j in jobs for _ in range(2))))
    target={}
    for i,key in enumerate(['control','network']):
        target[key]={k:round(mean(r[k] for r in rows[i::2]),4) for k in rows[0] if k not in ['map','seed','extent','ticks']}
    a,b=target['control'],target['network']
    assert not a['calls'] and b['changed'] and all(row['ticks']==1200 for row in rows)
    target['passes']=(b['exposed']<a['exposed'] or b['cover_in_contact']>a['cover_in_contact']) and b['loss']<=a['loss']*1.05 and b['shots']>=a['shots']*.95 and b['tight']<=a['tight']+1.
    print(target,flush=True)
    write(BASE/'fixed/report.json',dict(**target,rows=rows))

def matches():
    model=(BASE/'siting.json').as_posix()
    jobs=[dict(map=m,seed=9582304+OFFSET+71*j+i*41,ticks=1500,team=s,small=False,damaged=False,
               cash=2160,income=1,model=model) for j in range(2) for i,m in enumerate(MAPS) for s in (0,1)]
    with cf.ThreadPoolExecutor(max_workers=8) as pool:
        rows=list(pool.map(lambda t:worker(PREFIX+'duel',*t,'field_match'),enumerate(jobs)))
    for r in rows:
        assert r['tick']==1500 and r['minCash']>=0 and max(x['ledger'] for x in r['stats'])<=.01
    def delta(key):
        return [r['stats'][int(r['team'])][key]-r['stats'][1-int(r['team'])][key] for r in rows]
    vp=delta('vp')
    pairs=[mean(vp[i:i+2]) for i in range(0,len(vp),2)]
    m=dict(vp=mean(vp),pairs=pairs,ahead=sum(x>0 for x in pairs),loss=mean(delta('loss')),
           quality=mean(delta('quality')),calls=sum(x['calls'] for x in rows),changed=sum(x['changed'] for x in rows))
    m['passes']=m['vp']>=0 and m['ahead']>=4 and m['quality']>=0 and m['changed']>0
    print(m,flush=True)
    write(BASE/'duel/report.json',dict(**m,rows=rows))
if __name__=='__main__': (matches if 'matches' in sys.argv else fixed)()