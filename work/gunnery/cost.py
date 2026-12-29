from run import *
from statistics import median
cases=[]
for i,enabled in enumerate((False,True,True,False)):
    sec,msg=engine('pace_perf'+str(i),'traverse_bench',[] if enabled else ['--no-fire-pace'])
    lines=[line.split() for line in msg.splitlines() if line.startswith("TRAVERSE PERF ")]
    assert len(lines)==2
    for row in lines:
        def get(word,n=1):return float(row[row.index(word)+n])
        cases.append(dict(enabled=enabled,median=get("median"),p95=get("p95"),combat=get("combat",3),pop=get("pop"),shots=get("shots")))
    print(cases[-1])
stats=[]
for e in (False,True):
    stats.append({k:median(x[k] for x in cases if x["enabled"]==e) for k in ['median','p95','combat','pop','shots']})
write(HERE/'cost.json',dict(passes=cases,stats=stats))
print(stats)