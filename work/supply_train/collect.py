from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import subprocess,os,json
D=Path(__file__).resolve().parent
ROOT=D.parents[1]
engine=ROOT/"work/engine/Godot_v4.5.1-stable_win64_console.exe"
def load(mode,start,count,label):
    def job(i):
        dest=D/f"{label}{i}.json"
        env=dict(os.environ,APPDATA=str(D/f"routeprofile{i}"))
        Path(env["APPDATA"]).mkdir(exist_ok=True)
        args=[str(engine),"--headless","--path",str(ROOT/"godot"),"--log-file",str(D/f"route{i}.log"),"--script","res://tests/freight_arena.gd","--",mode,str(start+i*count),str(count),dest.as_posix()]
        r=subprocess.run(args,env=env,creationflags=subprocess.CREATE_NO_WINDOW,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=480)
        if r.returncode or b"ERROR:" in r.stdout:raise ValueError(r.stdout[:1300])
        rows=json.loads(dest.read_text())
        print(label,i,len(rows),sum(x['delivered']>0 for x in rows),flush=True)
        return rows
    with ThreadPoolExecutor(6) as pool:rows=sum(pool.map(job,range(6)),[])
    (D/f"{label}.json").write_text(json.dumps(rows))
    return rows
if __name__=="__main__":load("train",930000,16,"training")
