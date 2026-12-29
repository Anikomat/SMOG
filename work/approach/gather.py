"""Paired, deterministic real-simulation rollouts on cropped official terrain."""
from lab import *
import time

def collect(repeats, start=0, workers=8):
    jobs=[dict(map=m,index=i,seed=61250431+i*170003,start=start+24*j,n=24)
          for j in range(repeats) for i,m in enumerate(MAPS)]
    t=time.monotonic()
    result=batch('sample'+str(start),jobs,'approach_collect',workers)
    assert not any(r['errors'] for r in result)
    rows=[[job['map']]+row for job,r in zip(jobs,result) for row in r['rows']]
    counts=[sum(row[2]==j for row in rows) for j in range(6)]
    print('attempts',len(jobs)*24,'matched',len(rows),'outcomes',sum(len(r[3]) for r in rows),
          'roles',counts,'wall',round(time.monotonic()-t,1),flush=True)
    write(HERE/('data%d.json'%start),dict(jobs=jobs,rows=rows))

if __name__=='__main__': collect(*map(int,sys.argv[1:]))
