"""Measure inclusive costs on a disposable headless project, without changing game timing."""
from lab import *
import re,shutil
STORE=HERE/'performance'
CAPTURE=STORE/'baseline'
PROFILE=STORE/'profiled'
CAND=STORE/'opt'
def snapshot(out,base=GAME):
    for expr in ('project.godot','sim/*.gd','tests/*.gd','assets/**/*.json'):
        for f in base.glob(expr):
            dest=out/f.relative_to(base)
            dest.parent.mkdir(parents=True,exist_ok=True)
            shutil.copyfile(f,dest)
def edit(path,a,b):
    s=path.read_text('utf-8')
    assert s.count(a)==1,(path,a)
    path.write_text(s.replace(a,b),encoding='utf8',newline='\n')

def instrument(out):
    funcs={'battle':'advance move recover','spacing':'apply','tactics':'squad dense','approach':'plan screen',
           'relay':'prepare visible','doctrine':'plan','personnel':'deploy follow fire','siting':'contacts',
           'fire_position':'plan select options operator path_sample', 'front':'update','infantry_line':'update',
           'weapons':'resolve direct_fire scan shoot member_target','stability':'update','armour':'factor','terrain':'clear traversable route', 'fire_pace':'defer_shot', 'squad':'track'}
    names=['frame']
    for module,chosen in funcs.items():
        f=out/'sim'/(module+'.gd')
        s=f.read_text('utf8')
        for name in chosen.split():
            rg=r'^((?:static )?func '+name+r'\(([^)]*)\)(?:\s*->\s*\w+(?:\[\w+\])?)?:)[ \t]*\n'
            m=re.search(rg,s,flags=re.M)
            if m is None:
                print('skip',module,name,flush=True);continue
            args=','.join([re.split(r'[:=]',a)[0].strip() for a in m.group(2).split(',')]) if m.group(2) else ''
            head=m.group(1)
            body=re.split(r'\n[^\t\n]',s[m.end():],maxsplit=1)[0]
            void=head.endswith('void:') or ('->' not in head and re.search(r'\breturn[ \t]+[\w\.\-\[\{]',body) is None)
            returns='' if void else 'var res='
            idx=len(names); names.append(module+'.'+name)
            call=("\tvar prof_start=Time.get_ticks_usec()\n\t"+returns+"timed_"+name+"("+args+")\n"
                  +f"\tMeter.us[{idx}]+=Time.get_ticks_usec()-prof_start\n\tMeter.calls[{idx}]+=1\n"+('' if void else '\treturn res\n'))
            s=s[:m.start()]+head+'\n'+call+'\n'+head.replace('func '+name,'func timed_'+name)+'\n'+s[m.end():]
        s=s.rstrip()+'\n\nconst Meter=preload("res://tests/meter.gd")\n'
        f.write_text(s,encoding='utf8')
    (out/'tests/meter.gd').write_text('extends RefCounted\nstatic var us:='+str([0]*len(names))+'\nstatic var calls:='+str([0]*len(names))+'\n',encoding='utf8')
    f=out/'tests/suite.gd'
    bench=f.read_text(encoding='utf8').split('func bench(count: int):',1)[1]
    bench=bench.replace('for i in 40:', 'for i in 40:\n\t\tMeter.us.fill(0)\n\t\tMeter.calls.fill(0)').replace('\n\t\tif i >= 5:', '''
		Meter.us[0]=Time.get_ticks_usec()-t
		Meter.calls[0]=b.weapons.tested
		out.append([i+1,Meter.us.duplicate(),Meter.calls.duplicate()])
		if i >= 5:''')
    p=out/'tests/parts.gd'
    p.write_text('''extends SceneTree
const Battle=preload("res://sim/battle.gd")
const Meter=preload("res://tests/meter.gd")
var out:=[]
func _init():
	var args:=OS.get_cmdline_user_args()
	bench(int(args[1]))
	var file:=FileAccess.open(args[0],FileAccess.WRITE)
	file.store_string(JSON.stringify(out))
	file.close()
	quit()
func bench(count: int):'''+bench,encoding='utf8')
    write(STORE/'names.json',names)
def run(n,tag=''):
    f=STORE/f'split{n}{tag}.json'
    opts=[f.as_posix(),n]+(['--no-fire-sites'] if tag=='off' else [])
    sec,msg=engine('split'+str(n)+tag,'parts',opts,game=PROFILE)
    if not f.exists(): raise ValueError(msg[:1000])
    print('elapsed',sec,flush=True)
    show(n,tag)
def show(n,tag=''):
    wr=read(STORE/f'split{n}{tag}.json')
    import numpy as np
    labels=read(STORE/'names.json')
    t=np.array([q[1] for q in wr])*.001
    count=np.array([q[2] for q in wr])
    top=t[5:,0].argsort()[-4:]+5
    print('peaks',top+1,'median',np.median(t[5:,0]))
    for j,k in enumerate(labels):
        print(f'{k:25} {t[5:,j].mean():6.2f} ms {count[5:,j].mean():7.1f} calls     peaks',*[round(t[i,j],1) for i in top])
if __name__=='__main__':
    if 'base' in sys.argv:
        assert not CAPTURE.exists()
        snapshot(CAPTURE)
    if 'opt' in sys.argv: snapshot(CAND,CAPTURE)
    if 'show' in sys.argv: show(int(sys.argv[1]))
    else:
        snapshot(PROFILE,CAND if 'use' in sys.argv else CAPTURE)
        instrument(PROFILE)
        run(int(sys.argv[1]),'mod' if 'use' in sys.argv else '')
