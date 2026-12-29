import os,pathlib as pl,sys,re,shutil,subprocess as sp
here=pl.Path(__file__).resolve().parent
src=here.parent.parent/'godot'
dst=here/'diag'
dst.mkdir(exist_ok=True)
(dst/'assets/lod').mkdir(exist_ok=True,parents=True)
(dst/'sim').mkdir(exist_ok=True)
shutil.copyfile(src/'project.godot',dst/'project.godot')
for a in list((src/'assets').glob('*.json'))+[src/'assets/lod/landscape.json']:
    shutil.copyfile(a,dst/a.relative_to(src))
def instrument(text,names):
    for name in names:
        key=re.search(r'^(static )?func '+name+r'\((.*?)\)([^\n]*?):\s*\n',text,re.MULTILINE)
        if not key:continue
        call=','.join(v.split(':')[0].split('=')[0].strip() for v in key.group(2).split(',') if v.strip())
        prologue='static var n_'+name+':=0\nstatic var t_'+name+':=0\n'+key.group(0)
        prologue+='\tvar tick_=Time.get_ticks_usec()\n\tn_'+name+'+=1\n\t'
        val='->' in key.group(3) and 'void' not in key.group(3)
        if val:prologue+='var ret_='
        prologue+='_raw_'+name+'('+call+')\n\tt_'+name+'+=Time.get_ticks_usec()-tick_\n'
        if val:prologue+='\treturn ret_\n'
        text=text[:key.start()]+prologue+key.group(0).replace('func '+name,'func _raw_'+name)+text[key.end():]
        stats.append((f.stem,name))
    return text
names={'battle':'advance move recover','weapons':'scan observe resolve local_contact shoot member_target direct_fire sight_point barrage select_barrage','traffic':'intercept rebuild contacts friendly_at safe_speed','terrain':'clear passable route obstruction foliage altitude ground_segment rough','fire_geometry':'can_reach visible','structures':'first detour','personnel':'fire follow deploy','tactics':'squad decide','fire_position':'candidates evaluate choose plan review','fire_pace':'defer_shot','doctrine':'plan concentration','approach':'plan screen','siting':'plan route pick evaluate','airspace':'step','command_policy':'decide','garrison':'prepare reserve','rotation':'step','front':'update','spacing':'apply'}
stats=[]
for f in (src/'sim').glob('*.gd'):
    override=here/'fluid'/'sim'/f.name
    text=(override if 'fluid' in sys.argv and override.is_file() else f).read_text('utf8')
    if 'plain' not in sys.argv and f.stem in names:text=instrument(text,names[f.stem].split())
    (dst/'sim'/f.name).write_text(text,encoding='utf8')
suite=(src/'tests/suite.gd').read_text('utf8')
n=sys.argv[1] if len(sys.argv)>1 else '600'
suite='extends SceneTree\nconst Battle=preload("res://sim/battle.gd")\nfunc _init():\n\tbench('+n+')\n\tquit()\n\n'+suite[suite.index('func bench('):]
suite=suite.replace('for i in 40:','for i in 16:').replace('if i >= 5:', 'if i >= 2:').replace('[17]','[7]').replace('[33]','[12]').replace('35000','14000')
if "fluid" in sys.argv:suite+='\n\tprint("CACHE ",b.map.hit_count/16," ",b.map.miss_count/16)\n'
for s,k in stats:suite+=f'\n\tprint("{s}.{k} ",preload("res://sim/{s}.gd").n_{k}/16," ",snappedf(preload("res://sim/{s}.gd").t_{k}/16000.,.01))'
(dst/'probe.gd').write_text(suite,encoding='utf8')
exe=next((here.parent/'engine').glob('*stable_win64.exe'))
out=here/'diag.log'
with open(out,'w') as f:
    p=sp.run([str(exe),'--headless','--path',str(dst),'--script','res://probe.gd'],env=dict(os.environ,APPDATA=str(here/'profile')),timeout=210,stdout=f,stderr=sp.STDOUT,creationflags=sp.CREATE_NO_WINDOW)
print(out.read_text(encoding='utf8',errors='replace')[:1800])
