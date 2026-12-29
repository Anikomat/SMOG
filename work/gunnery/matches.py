"""Complete production matches. Hold physics, pre-existing AI & economies fixed."""
from run import *
from statistics import mean
def trial(name,i,j):
    d=HERE/'runs'/name/str(i)
    job=d/'job.json'
    out=d/'result.json'
    write(job,j)
    sec,_=engine(name+'_'+str(i),'fire_match',[job.as_posix(),out.as_posix()],timeout=3200)
    a=read(out)
    assert a['seed']==j['seed'] and a['team']==j['team'] and a['map']==j['map']
    assert a['minCash']>=0 and all(s['ledger']<=.01 for s in a['stats'])
    assert a['tick']==j['ticks'] or 0<=a['winner']<=1
    assert a['calls'][1-j['team']]==0 or j.get('both')
    return (i,j['map'],j['team'],a['tick'],a['winner'],[s['vp'] for s in a['stats']],a['calls'],sec)
def report(name,n):
    path=HERE/'runs'/name
    rows=[read(path/str(i)/'result.json') for i in range(n)]
    def net(r,k):
        t=int(r['team'])
        return r['stats'][t][k]-r['stats'][1-t][k]
    pairs=[]
    for a,b in zip(rows[::2],rows[1::2]):
        assert a['team']==0 and b['team']==1 and a['seed']==b['seed'] and a['map']==b['map']
        pairs.append(dict(map=a['map'],seed=a['seed'],**{k:round((net(a,k)+net(b,k))*.5,4)
                           for k in ['vp','loss','quality','held','ready','service']}))
    stats=dict(games=n,wins=sum(r['winner']==r['team'] for r in rows),complete=sum(r['winner']>=0 for r in rows),
        vp=round(mean(p['vp'] for p in pairs),3),quality=round(mean(p['quality'] for p in pairs),3),
        loss=round(mean(p['loss'] for p in pairs),3),held=round(mean(p['held'] for p in pairs),3),
        calls=sum(r['calls'][int(r['team'])] for r in rows),
        choices=[sum(r['choices'][int(r['team'])][i] for r in rows) for i in range(3)],
        margins=[p['vp'] for p in pairs])
    for t in range(2):
        agg=Counter()
        for r in rows:
            for d in r['direct'][int(r['team'])^t].values():
                for k,v in d.items():
                    if k!='rounds': agg[k]+=v
        stats[['treatment','control'][t]]=dict(agg)
    write(path/'report.json',dict(stats=stats,pairs=pairs,rows=rows))
    print(stats)
if __name__=='__main__':
    name,workers,ticks,count=sys.argv[1:5]
    seed=int(sys.argv[5]) if len(sys.argv)>5 else 18380019
    opt={}
    if 'live' not in sys.argv: opt['path']=(HERE/'candidate.json').as_posix()
    if 'both' in sys.argv: opt['both']=True
    cases=[]
    for j in range(int(count)):
        for i,m in enumerate(['valley','basin','west','lake']):
            for t in range(2):
                job=dict(map=m,seed=seed+j*911+i*107,team=t,ticks=int(ticks),small=False,damaged=False,cash=2160,income=1,trace=True,**opt)
                if 'joint' in sys.argv:
                    job['teams']=[(GAME/'assets').as_posix()]*2
                    job['teams'][t]=(HERE/'combined').as_posix()
                cases.append((name,len(cases),job))
    if name=='smoke': cases=cases[:2]
    batch(trial,cases,int(workers))
    report(name,len(cases))
