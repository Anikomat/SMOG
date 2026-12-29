"""Same pressure test in opposite run orders. Measure wall time outside model decisions."""
from verify import *

def once(root, i):
    p=HERE/'pressure'/str(i)
    p.mkdir(parents=True,exist_ok=True)
    log=p/'suite.log'
    cmd=[str(GODOT),'--headless','--path',str(root),'--log-file',str(log),'--script','tests/suite.gd','--quit-after','3000']
    result=subprocess.run(cmd,env=dict(os.environ,APPDATA=str(p)),stdout=subprocess.PIPE,stderr=subprocess.STDOUT,
                          timeout=240,creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0))
    raw=log.read_text(encoding='utf-8')
    assert not result.returncode and 'ERROR' not in raw and 'FAILURES 0' in raw,raw[:500]
    rows=re.findall(r'(\d+) simulation \+ snapshot ms median ([0-9.]+) p95 ([0-9.]+)',raw)
    assert len(rows)==3
    print(i,root.name,rows,flush=True)
    return {k:dict(median=float(t),p95=float(hi)) for k,t,hi in rows}

def pressure():
    summary={}
    history={'reference':[],'current':[]}
    version=signature()
    assert (ROOT/'godot/tests/suite.gd').read_text('utf-8')==(HERE/'reference/tests/suite.gd').read_text('utf-8')
    for i,name in enumerate(['current','reference','reference','current']):
        root=ROOT/'godot' if name=='current' else HERE/'reference'
        history[name].append(once(root,i))
    for label,runs in history.items():
        summary[label]={k:{m:round(mean(r[k][m] for r in runs),2) for m in ['median','p95']} for k in runs[0]}
    assert version==signature()
    write(HERE/'pressure.json',dict(signature=version,summary=summary,runs=history))
    print(summary)
if __name__=='__main__':pressure()
