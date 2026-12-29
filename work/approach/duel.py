"""Switch the two AIs on every map/seed. VP margin is from candidate perspective."""
from lab import *

def jobs(a):
    rows=[dict(map=m,seed=a.seed+j*911+i*107,team=t,ticks=a.ticks,small=False,damaged=False,
                 cash=2160,income=1,model_path=a.weights,variant=a.variant,control=a.control,trace=True)
            for j in range(a.count) for i,m in enumerate(MAPS) for t in (0,1)]
    if a.variant=='active':
        for row in rows: row.pop('model_path')
    return rows

def evaluate(rows):
    def diff(r,k):
        t=int(r['team'])
        return r['stats'][t][k]-r['stats'][1-t][k]
    pairs=[]
    for a,b in zip(rows[::2],rows[1::2]):
        assert a['team']==0 and b['team']==1 and a['seed']==b['seed'] and a['map']==b['map']
        pairs.append(dict(map=a['map'],seed=a['seed'],**{k:round((diff(a,k)+diff(b,k))*.5,4)
                           for k in ['vp','loss','quality','held','ready','service']}))
    margins=[p['vp'] for p in pairs]
    return dict(games=len(rows),ahead=sum(v>0 for v in margins),behind=sum(v<0 for v in margins),
                tied=margins.count(0),wins=sum(r['winner']==r['team'] for r in rows),
                complete=sum(r['winner']>=0 for r in rows),vp=round(mean(margins),4),
                quality=round(mean(p['quality'] for p in pairs),4),loss=round(mean(p['loss'] for p in pairs),3),
                choices=sum(r['route_choices'] for r in rows),bends=sum(r['bends'] for r in rows),
                margins=margins),pairs

def run_duels(a):
    folder='runs/'+a.name
    cases=jobs(a)
    rows=batch(folder,cases,'approach_match',a.workers)
    for j,r in zip(cases,rows):
        assert r['seed']==j['seed'] and r['minCash']>=0 and all(s['ledger']<=.01 for s in r['stats'])
        assert r['tick']==j['ticks'] or 0<=r['winner']<=1
    stats,pairs=evaluate(rows)
    write(HERE/folder/'report.json',dict(variant=a.variant,control=a.control,stats=stats,pairs=pairs,rows=rows))
    print(a.name, stats,flush=True)

if __name__=='__main__': run_duels(options())
