from run import D,ROOT,engine
from pathlib import Path
import shutil,subprocess,os,json,time
G=ROOT/'godot'
def prepare(i):
    d=D/'pools'/str(i)
    d.mkdir(exist_ok=True,parents=True)
    for folder in ('assets','native','.godot','sim'):
        (d/folder).mkdir(exist_ok=True)
    for p in [*G.glob('assets/*.json'),*G.glob('sim/*.gd'),G/'native/smog.dll',G/'native/smog.gdextension',G/'.godot/extension_list.cfg']:
        shutil.copyfile(p,d/p.relative_to(G))
    for name in ['four_lakes','moscow']:
        for p in (G/'assets'/name).rglob('*.json'):
            out=d/p.relative_to(G)
            out.parent.mkdir(exist_ok=True,parents=True)
            shutil.copyfile(p,out)
    shutil.copyfile(D/'arena.gd',d/'arena.gd')
    shutil.copyfile(G/'assets/air_policy.json',d/'air_ref.json')
    (d/'project.godot').write_text('config_version=5\n[application]\nconfig/name="LargeArena"\n[threading]\nworker_pool/max_threads=2\n')
    (d/'counts.gd').write_text('extends RefCounted\nstatic var hits:={}\nstatic func mark(k:String):\n\thits[k]=hits.get(k,0)+1\n')
    for name,anchor,key in [
        ('approach','forecast=brain.evaluate','approach'),('doctrine','values=brain.evaluate','doctrine'),
        ('intent_policy','if ready: out=brain.evaluate','intent'),('fire_position','value=brain.evaluate','fire_position'),
        ('fire_pace','value=brain.evaluate','mobile_fire'),('fire_table','var w:PackedFloat32Array=grid.selection.weights','fire_selection'),
        ('fire_selection','var threat:=0.','fire_selection'),('ground_pace','var accel:float=1.18','ground_pace'),('group_policy','return rows[3+density][0]','group_policy'),
        ('economy','var a:=infer','economy'),('support_target','return (contacts.size()+1.','support')]:
        path=d/'sim'/f'{name}.gd'
        src=path.read_text(encoding='utf-8-sig')
        assert src.count('\t'+anchor)==1,(name,anchor)
        path.write_text(src.replace('\t'+anchor,f'\tpreload("res://counts.gd").mark("{key}")\n\t'+anchor),encoding='utf-8')
    return d
def play(d,weights,m,s,ticks,variant):
    for name,obj in weights.items():
        (d/'assets'/f'{name}.json').write_text(json.dumps(obj))
    if 'support' in weights:
        x,y=weights['support']['weights']
        src=(G/'sim/support_target.gd').read_text(encoding='utf-8-sig')
        src=src.replace('\treturn (contacts.size()+1.', '\tpreload("res://counts.gd").mark("support")\n\treturn (contacts.size()+1.')
        assert 'risk*2.-.9*cost' in src
        (d/'sim/support_target.gd').write_text(src.replace('risk*2.-.9*cost',f'risk*{x} - {y}*cost'),encoding='utf-8')
    args=[str(engine),'--headless','--path',str(d),'--log-file',str(d/'trace.log'),'--script','res://arena.gd','--',m,str(s),str(ticks),str(variant),'--sim-serial']
    r=subprocess.run(args,env=dict(os.environ,APPDATA=str(d/'profile')),capture_output=True,creationflags=subprocess.CREATE_NO_WINDOW,timeout=150)
    buf=r.stdout+r.stderr
    if r.returncode or b'ERROR:' in buf or b'WARNING:' in buf:
        raise RuntimeError(buf[:1500])
    row=json.loads((d/'result.json').read_text())
    assert row['ticks']==ticks and row['seed']==s and row['native']
    return row
if __name__=='__main__':
    import sys
    d=prepare('probe')
    start=time.time()
    print(play(d,{},'moscow',112223,int(sys.argv[1]),int(sys.argv[2])),time.time()-start)
