from pathlib import Path
import subprocess, json, os, sys, shutil
from concurrent.futures import ThreadPoolExecutor
D=Path(__file__).resolve().parent
ROOT=D.parents[1]
engine=ROOT/"work/engine/Godot_v4.5.1-stable_win64_console.exe"
def run(stage,seeds,options,limit=2200,workers=6):
    folder=D/stage
    folder.mkdir(exist_ok=True)
    if not (D/'reference.json').exists():
        shutil.copyfile(ROOT/'godot/assets/freight.json',D/'reference.json')
    def job(key):
        m,s,p=key
        target=folder/f"{m}-{s}-{p}.json"
        model=D/("candidate.json" if p==-2 else "reference.json")
        if '--resume' not in sys.argv or not target.exists() or target.stat().st_mtime < model.stat().st_mtime:
            worker=target.with_suffix("")
            env=dict(os.environ,APPDATA=str(worker))
            cmd=[str(engine),"--headless","--path",str(ROOT/"godot"),"--log-file",str(target.with_suffix(".log")),"--script","res://tests/large_freight.gd","--",m,str(s),str(p),str(limit),model.as_posix(),target.as_posix()]
            result=subprocess.run(cmd,env=env,capture_output=True,creationflags=subprocess.CREATE_NO_WINDOW,timeout=360)
            log=result.stdout+result.stderr
            if result.returncode or b"ERROR:" in log:
                raise RuntimeError(log[:1400])
        r=json.loads(target.read_text())
        rows=r["rows"]
        assert len(rows)==6 and all(v["finished"] for v in rows)
        print(stage,m,s,p,r["ticks"],"deliver",int(sum(x["delivered"] for x in rows)),"dead",sum(x["dead"] for x in rows),"features",sum(bool(x["x"]) for x in rows),"calls",r["calls"],flush=True)
        return rows
    jobs=[(m,s,p) for s,m in seeds for p in options]
    with ThreadPoolExecutor(workers) as pool:
        rows=sum(pool.map(job,jobs),[])
    (D/f"{stage}.json").write_text(json.dumps(rows))
    return rows
def maps(start,n):
    return [(s,"four_lakes" if s%4 in [0,3] else "moscow") for s in range(start,start+n)]
if __name__=="__main__":
    if sys.argv[1]=="train":run("train",maps(990100,12),range(5))
    if sys.argv[1]=="test":run("test",maps(993000,12),[-1,-2])
