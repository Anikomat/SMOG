from lab import *
from freeze import freeze
from pathlib import Path
import re
def test():
    root=HERE/'checkpoints'/'air_layout'
    if not root.exists(): freeze('air_layout')
    sim=(ROOT/'godot/tests/fixtures/air.gd').read_text('utf-8')
    check=(ROOT/'godot/tests/air_exercise.gd').read_text('utf-8')
    def try_loc(pair):
        x,y=pair
        name=f'layout_{-x}_{-y}'
        src=sim.replace('const SHIFT:=Vector2(-50.,-25.)',f'const SHIFT:=Vector2({x}.,{y}.)')
        (root/'sim'/(name+'.gd')).write_text(src,'utf-8')
        (root/'tests'/(name+'.gd')).write_text(check.replace('tests/fixtures/air.gd','sim/'+name+'.gd'),'utf-8')
        result=subprocess.run([str(GODOT),'--headless','--path',str(root),'--log-file',str(root/(name+'.log')),'--script','tests/'+name+'.gd','--quit-after','2'],
                stdout=subprocess.PIPE,stderr=subprocess.STDOUT,env=dict(os.environ,APPDATA=str(root)),timeout=60,creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0))
        raw=result.stdout.decode(errors='replace')
        assert 'ERROR' not in raw, raw[:300]
        print(pair,result.returncode,re.findall(r'events (.*)',raw)[0].strip(),re.findall(r'"strikes": ([0-9]+)',raw),flush=True)
    with cf.ThreadPoolExecutor(4) as pool:
        list(pool.map(try_loc,[(-50,-20),(-50,-30),(-45,-25),(-55,-25),(-40,-25),(-60,-25),(-25,-25),(-75,-25)]))
if __name__=='__main__': test()
