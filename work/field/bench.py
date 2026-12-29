"""Controlled baseline, mechanism, and trained policy comparisons."""
import os,sys,subprocess,json,concurrent.futures as cf,statistics
from pathlib import Path
HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[1]
EXE=ROOT/'work/engine/Godot_v4.5.1-stable_win64_console.exe'
MAPS=['valley','basin','west','lake']
def read(p): return json.loads(p.read_text(encoding='utf-8'))
def write(p,obj): p.write_text(json.dumps(obj,indent=2)+'\n',encoding='utf-8')
def worker(mode,i,job,script='field_arena'):
    d=HERE/mode/str(i)
    d.mkdir(exist_ok=True,parents=True)
    work=HERE/'before' if mode=='original' else ROOT/'godot'
    src,out=d/'in.json',d/'out.json'
    write(src,job)
    write(out,{})
    cmd=[EXE,'--headless','--path',work,'--log-file',d/'game.log','--script','tests/'+script+'.gd','--quit-after','2','--',src.as_posix(),out.as_posix()]
    if mode=='trial': cmd.append('--siting-trial')
    result=subprocess.run(cmd,env=dict(os.environ,APPDATA=str(d)),stdout=subprocess.PIPE,stderr=subprocess.STDOUT,
                          creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0),timeout=240)
    if result.returncode or b'ERROR:' in result.stdout: raise ValueError(result.stdout[-1400:].decode(errors='replace'))
    r=read(out)
    if not r: raise ValueError('empty result')
    return r

def compare(mode,n=3):
    jobs=[dict(map=m,seed=9270400+73*j+i*106,ticks=1200,mode=mode) for j in range(n) for i,m in enumerate(MAPS)]
    if mode=='candidate':
        for job in jobs: job['model']=(HERE/'siting.json').as_posix()
    with cf.ThreadPoolExecutor(max_workers=8) as pool:
        rows=list(pool.map(lambda t:worker(mode,*t),enumerate(jobs)))
    assert all(r['seed']==j['seed'] and r['ticks']==j['ticks'] and r['active'] and r['first']>0 for r,j in zip(rows,jobs)),rows
    stats={k:round(statistics.mean(r[k] for r in rows),3) for k in rows[0] if k not in ['map','seed','extent','ticks']}
    write(HERE/mode/'report.json',dict(stats=stats,rows=rows))
    print(mode,stats)
if __name__=='__main__': compare(sys.argv[1],int(sys.argv[2]) if len(sys.argv)>2 else 3)