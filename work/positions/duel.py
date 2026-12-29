"""Switch one variable between paired games. Old fire timing is active for both sides."""
from lab import *
from statistics import mean
MAPS=['valley','basin','west','lake']
def run(name,i,j,short):
    d=HERE/'runs'/name/str(i)
    f=d/'job.json'; out=d/'result.json'
    write(f,j)
    sec,msg=engine(name+'_'+str(i),'site_field' if short else 'site_match',[f.as_posix(),out.as_posix()],timeout=2400)
    a=read(out)
    assert a['map']==j['map'] and a['seed']==j['seed']
    a['team']=j['team']
    if not short:
        assert a['minCash']>=0 and all(s['ledger']<=.01 for s in a['stats'])
        assert a['tick']==j['ticks'] or 0<=a['winner']<=1
    if j['team'] in [0,1]: assert a['inferences'][1-j['team']]==0
    write(out,a)
    return i,j['map'],j['team'],a.get('tick',a.get('ticks')),[s['vp'] for s in a['stats']],a['orders'][j['team']%2],a['rolling'][j['team']%2],sec
def aggregate(rows):
    stats=dict(games=len(rows),wins=sum(r.get('winner')==r['team'] for r in rows),complete=sum(r.get('winner',-1)>=0 for r in rows))
    def net(r,k):
        t=int(r['team'])
        return r['stats'][t][k]-r['stats'][1-t][k]
    pairs=[]
    fields=['vp','loss']+(['quality','held','ready','service'] if 'winner' in rows[0] else ['distance','live'])
    for a,b in zip(rows[::2],rows[1::2]):
        assert a['seed']==b['seed'] and a['map']==b['map'] and a['team']==0 and b['team']==1
        pairs.append(dict(map=a['map'],seed=a['seed'],**{k:round(.5*(net(a,k)+net(b,k)),4) for k in fields}))
    stats.update({k:round(mean(p[k] for p in pairs),3) for k in fields})
    stats.update(ahead=sum(p['vp']>0 for p in pairs),behind=sum(p['vp']<0 for p in pairs),
                 margins=[p['vp'] for p in pairs],orders=[sum(r['orders'][int(r['team'])][j] for r in rows) for j in range(5)])
    stats.update({k:sum(r[k][int(r['team'])] for r in rows) for k in ['rolling','lost','considered','inferences']})
    for side,name in enumerate(['candidate','control']):
        counts=Counter()
        specialist=Counter()
        for a in rows:
            t=int(a['team'])^side
            for k,v in a['direct'][t].items():
                counts.update(v)
                if k!='5': specialist.update(v)
        stats[name]=dict(counts)
        stats[name+'_focus']=dict(specialist)
    return dict(stats=stats,pairs=pairs,rows=rows)
def cases(short,ticks,count,seed,model):
    opts=dict(mode='expanded') if short else dict(small=False,damaged=False,cash=2160,income=1,trace=True)
    if model!='live': opts['site_model']=(HERE/model).as_posix()
    return [dict(map=m,team=t,ticks=ticks,seed=seed+911*j+107*k,**opts) for j in range(count) for k,m in enumerate(MAPS) for t in [0,1]]
def execute(name,short,workers,jobs):
    batch(run,[(name,i,j,short) for i,j in enumerate(jobs)],workers)
    rows=[read(HERE/'runs'/name/str(i)/'result.json') for i in range(len(jobs))]
    result=aggregate(rows)
    write(HERE/'runs'/name/'report.json',result)
    print(name,{k:v for k,v in result['stats'].items() if not isinstance(v,dict)})
    return result
if __name__=='__main__':
    name,kind,workers,ticks,count,seed,model=sys.argv[1:8]
    short=kind=='field'
    execute(name,short,int(workers),cases(short,int(ticks),int(count),int(seed),model))
