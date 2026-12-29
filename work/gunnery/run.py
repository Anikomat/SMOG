"""Finite local simulations. Every worker gets its own Godot user directory."""
import json, os, subprocess, sys, time
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
from collections import Counter
os.environ['OPENBLAS_NUM_THREADS']='1'
os.environ['OMP_NUM_THREADS']='1'
HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[1]
ENGINE=ROOT/'work/engine/Godot_v4.5.1-stable_win64_console.exe'
GAME=ROOT/'godot'
SPLITS={'train':(13170000,32760),'dev':(15350000,4200),'test':(17490000,8400)}
def write(p,obj):
    p.parent.mkdir(parents=True,exist_ok=True)
    p.write_text(json.dumps(obj,ensure_ascii=False,allow_nan=False,separators=(',',':')),encoding='utf8')
def read(p):
    return json.loads(p.read_text(encoding='utf8'))
def engine(name,script,args,timeout=700):
    profile=HERE/'profile'/name
    profile.mkdir(parents=True,exist_ok=True)
    log=HERE/'logs'/(name+'.log')
    cmd=[str(ENGINE),'--headless','--path',str(GAME),'--log-file',str(log),'--script','tests/'+script+'.gd','--quit-after','2','--',*[str(x) for x in args]]
    started=time.time()
    res=subprocess.run(cmd,env=dict(os.environ,APPDATA=str(profile)),creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0),
                       stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=timeout,cwd=ROOT)
    msg=res.stdout.decode('utf8','replace')
    if res.returncode or 'ERROR:' in msg or 'FAIL ' in msg:
        raise RuntimeError(name+' '+str(res.returncode)+' '+msg[:1100])
    return round(time.time()-started,1),msg
def batch(fn,inputs,workers):
    with ThreadPoolExecutor(max_workers=workers) as pool:
        jobs=[pool.submit(fn,*j) for j in inputs]
        for j in as_completed(jobs): print(j.result(),flush=True)
        return [j.result() for j in jobs]
def collect(split,offset,n):
    file=HERE/'data'/split/(str(offset)+'.json')
    file.parent.mkdir(parents=True,exist_ok=True)
    elapsed,msg=engine('drill_'+split+str(offset),'fire_drill',[file.as_posix(),offset,n])
    data=read(file)
    assert n>=len(data)>.40*n and all(isinstance(r[0],int) or int(r[0])==r[0] for r in data)
    assert len({r[0] for r in data})==len(data)
    return split,offset,n,len(data),elapsed
def dataset(split):
    start,n=SPLITS[split]
    log=read(HERE/'data'/(split+'.json'))
    assert sum(r[2] for r in log)==n
    records=[]
    for _,offset,count,size,_ in log:
        assert start<=offset and offset+count<=start+n
        rows=read(HERE/'data'/split/(str(offset)+'.json'))
        assert len(rows)==size
        records.extend(rows)
    assert len({int(r[0]) for r in records})==len(records)
    return records
if __name__=='__main__':
    jobs=[]
    for name,(lo,n) in SPLITS.items():
        for delta in range(0,n,1260): jobs.append((name,lo+delta,min(1260,n-delta)))
    logs=batch(collect,jobs,int(sys.argv[1]) if len(sys.argv)>1 else 7)
    for name in SPLITS:
        write(HERE/'data'/(name+'.json'),[row for row in logs if row[0]==name])
        rows=dataset(name)
        print(name,len(rows),'legal actions',sum(len(r[2]) for r in rows),'families',len(Counter(r[0]%21 for r in rows)))
