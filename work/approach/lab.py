"""Godot paired movement exercises. The renderer and OS clock have no part in selection."""
import os, sys, json, subprocess, argparse, statistics, hashlib, concurrent.futures as cf
from pathlib import Path
HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[1]
GODOT=ROOT/'work/engine/Godot_v4.5.1-stable_win64_console.exe'
MAPS=['valley','basin','west','lake']
mean=statistics.mean

def read(p):
    return json.loads(p.read_text('utf-8'))

def write(p, data):
    p.parent.mkdir(parents=True,exist_ok=True)
    t=p.with_suffix('.writing')
    t.write_text(json.dumps(data,allow_nan=False,ensure_ascii=False,indent=1)+'\n','utf-8')
    t.replace(p)

def run(folder,n,job,script,project='godot'):
    if project=='godot' and os.getenv('HEGU_SNAPSHOT'):
        project=HERE/'checkpoints'/os.environ['HEGU_SNAPSHOT']
    target=HERE/folder/str(n)
    target.mkdir(parents=True,exist_ok=True)
    src=target/'input.json'
    out=target/'output.json'
    write(src,job)
    write(out,{})
    cmd=[str(GODOT),'--headless','--path',str(ROOT/project),'--log-file',str(target/'godot.log'),
         '--script','tests/'+script+'.gd','--quit-after','2','--',src.as_posix(),out.as_posix()]
    result=subprocess.run(cmd,env=dict(os.environ,APPDATA=str(target)),stdout=subprocess.PIPE,
               stderr=subprocess.STDOUT,timeout=1500,creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0))
    if result.returncode or b'ERROR:' in result.stdout or b'SCRIPT ERROR' in result.stdout:
        raise ValueError((n,result.stdout[:1350].decode(errors='replace')))
    res=read(out)
    if not res: raise ValueError('empty result '+str(n))
    return res

def batch(folder,jobs,script,workers=8,project='godot'):
    with cf.ThreadPoolExecutor(max_workers=workers) as pool:
        return list(pool.map(lambda p:run(folder,p[0],p[1],script,project),enumerate(jobs)))

def fixed_jobs(count,base):
    return [dict(seed=base+i*91+k*1013,map=m,mode='expanded',ticks=1200)
            for k in range(count) for i,m in enumerate(MAPS)]

def fields(a):
    cases=fixed_jobs(a.count,a.seed)
    if a.variant!='reference':
        for j in cases:
            j.update(variant=a.variant)
            if a.variant!='active': j.update(model_path=a.weights)
    folder='runs/'+a.name
    project=HERE/'reference' if a.variant=='reference' else 'godot'
    rows=batch(folder,cases,'approach_audit',a.workers,project)
    assert all(r['first']>0 and r['ticks']==j['ticks'] and r['seed']==j['seed'] and r['map']==j['map']
               for r,j in zip(rows,cases))
    stats=summary(rows)
    write(HERE/folder/'report.json',dict(variant=a.variant,stats=stats,rows=rows))
    print(a.name, stats,flush=True)

def summary(rows):
    out={k:round(mean(r[k] for r in rows),4) for k in rows[0] if k not in ['seed','extent','ticks','map'] and isinstance(rows[0][k],(int,float))}
    if 'first_cap' in rows[0]:
        cap=[r['first_cap'] for r in rows if r['first_cap']>=0]
        out['first_cap']=round(mean(cap),4) if cap else None
        out['no_capture']=len(rows)-len(cap)
    return out

def options():
    p=argparse.ArgumentParser()
    p.add_argument('name')
    p.add_argument('--count',type=int,default=3)
    p.add_argument('--seed',type=int,default=26571000)
    p.add_argument('--workers',type=int,default=8)
    p.add_argument('--variant',default='reference')
    p.add_argument('--weights',default=(HERE/'forecast.json').as_posix())
    p.add_argument('--control',default='reference')
    p.add_argument('--ticks',type=int,default=1500)
    return p.parse_args()

if __name__=='__main__': fields(options())
