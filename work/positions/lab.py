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
SPLITS={'train':(22200000,39600),'dev':(23550000,6600),'test':(30910000,9900)}
def write(p,obj):
    p.parent.mkdir(parents=True,exist_ok=True)
    p.write_text(json.dumps(obj,ensure_ascii=False,allow_nan=False,separators=(',',':')),encoding='utf8')
def read(p):
    return json.loads(p.read_text(encoding='utf8'))
def engine(name,script,args,timeout=700,game=None,quit_after=2):
    profile=HERE/'profile'/name
    profile.mkdir(parents=True,exist_ok=True)
    log=HERE/'logs'/(name+'.log')
    cmd=[str(ENGINE),'--headless','--path',str(game or GAME),'--log-file',str(log),'--script','tests/'+script+'.gd','--quit-after',str(quit_after),'--',*[str(x) for x in args]]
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

def collect(split,key,n,model=None):
    part=split if not model else 'replay'
    f=HERE/'crops'/part/(str(key)+'.json')
    f.parent.mkdir(parents=True,exist_ok=True)
    args=[f.as_posix(),key,n]+([str(model)] if model else [])
    # The release refined braking after training. Preserve the exact sample generator.
    project=HERE/'original_test'/'godot' if split in ('train','dev') else GAME
    elapsed,_=engine('sites_'+part+str(key),'site_drill',args,game=project)
    data=read(f)
    assert n>=len(data)>.22*n
    assert len({r[0] for r in data})==len(data)
    return part,key,n,len(data),elapsed
def jobs(part,model=None):
    m,n=SPLITS[part]
    return [(part,m+d,min(660,n-d),model) for d in range(0,n,660)]
def dataset(split):
    p='test' if split=='replay' else split
    data=[]
    for _,k,n,_ in jobs(p):
        batch=read(HERE/'crops'/split/(str(k)+'.json'))
        assert all(k<=r[0]<k+n for r in batch)
        data+=batch
    assert len(data)==len(set(r[0] for r in data))
    return data
if __name__=='__main__':
    names=sys.argv[2:] or list(SPLITS)
    logs=batch(collect,[j for split in names for j in jobs(split)],int(sys.argv[1]))
    for split in names:
        data=dataset(split)
        log=dict(accepted=len(data),actions=sum(len(r[7]) for r in data),roles=dict(Counter(r[1] for r in data)),workers=[r for r in logs if r[0]==split])
        write(HERE/'crops'/(split+'.json'),log)
        print(split,log['accepted'],log['actions'],log['roles'])
