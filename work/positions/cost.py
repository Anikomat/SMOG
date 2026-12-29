"""Compare A/B/B/A in separate engine processes, without concurrent matches."""
from lab import *
from statistics import median
import re
def test(enabled,i):
    args=[] if enabled else ['--no-fire-sites']
    tag='bench'+str(i)+('_on' if enabled else '_off')
    sec,msg=engine(tag,'traverse_bench',args)
    parsed=[]
    def store(size,num,mid,p95,pop,shots,frame=0.,fp95=0.):
        parsed.append(dict(enabled=enabled,run=i,size=size,pass_id=num,median=mid,p95=p95,pop=pop,shots=shots,snapshot=frame,snapshot_p95=fp95))
    for s in msg.splitlines():
        if not s.startswith('TRAVERSE PERF'): continue
        row=s.split()
        def take(k):return float(row[row.index(k)+1])
        store(320,int(row[2]),take('median'),take('p95'),take('pop'),take('shots'))
    assert len(parsed)==2
    sec,msg=engine('density'+tag,'suite',args)
    assert 'FAILURES 0' in msg
    snap={}
    for s in msg.splitlines():
        if 'simulation + snapshot ms median' in s:
            k=int(s.split()[0]); snap[k]=[float(x) for x in re.findall(r'(?:median|p95) ([0-9.]+)',s)]
        if 'squads / 5Hz ms median' not in s: continue
        row=s.split(); k=int(row[0])
        store(k,0,take('median'),take('p95'),take('remaining'),take('volleys'),*snap[k])
    assert len(parsed)==5
    print(tag,[(r['size'],r['median'],r['p95']) for r in parsed])
    return parsed
def summary(passes):
    a={}
    for k in (200,320,1000,2000):
        a[str(k)]={}
        for on in (False,True):
            rows=[r for r in passes if r['size']==k and r['enabled']==on]
            a[str(k)]['on' if on else 'off']={n:round(median(r[n] for r in rows),3) for n in ['median','p95','pop','shots','snapshot','snapshot_p95']}
    return a
if __name__=='__main__':
    traces=[]
    for i,enabled in enumerate([False,True,True,False]):
        traces.extend(test(enabled,i))
        write(HERE/'timings.json',traces)
    summary_=summary(traces)
    write(HERE/'cost.json',dict(passes=traces,stats=summary_))
    print({k: [b['off']['median'],b['on']['median'],b['off']['p95'],b['on']['p95']] for k,b in summary_.items()})
