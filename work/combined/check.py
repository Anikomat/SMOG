import pathlib as pl,os,sys,concurrent.futures as cf,subprocess as sp,re,time
here=pl.Path(__file__).resolve().parent
root=here.parent.parent
exe=next((root/'work'/'engine').glob('*stable_win64.exe'))
project=root/'godot'
def task(name):
    script=project/'tests'/(name+'.gd')
    assert script.read_text(encoding='utf-8-sig').startswith('extends SceneTree'),name
    prof=here/'profile'/name
    prof.mkdir(exist_ok=True,parents=True)
    out=here/(name+'.log')
    t=time.monotonic()
    args=[str(exe),'--headless','--path',str(project),'--script','res://tests/'+name+'.gd','--quit-after','3500']
    try:
        with open(out,'w') as f:
            p=sp.run(args,env=dict(os.environ,APPDATA=str(prof),LOCALAPPDATA=str(prof)),timeout=140,stdout=f,stderr=sp.STDOUT,creationflags=sp.CREATE_NO_WINDOW)
    except sp.TimeoutExpired:
        print('TIMEOUT',name,flush=True);return False
    data=out.read_text(encoding='utf-8',errors='replace').splitlines()
    errors=[x[:135] for x in data if re.search(r'ERROR:|^FAIL |failed: [1-9]|failures [1-9]',x)]
    print(name,p.returncode,round(time.monotonic()-t,1),len(errors), ' | '.join(list(dict.fromkeys(errors))[:3]) if errors else (data[-1][:94] if data else '?'),flush=True)
    return not errors and p.returncode==0
if __name__=='__main__':
    with cf.ThreadPoolExecutor(4) as pool:
        ok=list(pool.map(task,sys.argv[1:]))
    sys.exit(int(False in ok))
