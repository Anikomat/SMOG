from run import D,ROOT,engine
from pathlib import Path
import shutil,subprocess,os,json,time,math
# Long native evaluations may pin their simulation, models and maps while
# other training passes finish. Never use a worker's policies as a baseline.
G=Path(os.environ.get('SMOG_LARGE_PROJECT',ROOT/'godot')).resolve()
MAPS=('four_lakes','moscow')
SCENARIOS=('air','patrol','intermittent','support','full')
SUPPORT=json.loads((G/'assets/support_policy.json').read_text(encoding='utf-8-sig'))

def once(src,anchor,replacement,name):
    if src.count(anchor)!=1:
        raise RuntimeError(f'{name}: expected one instrumentation site for {anchor!r}, got {src.count(anchor)}')
    return src.replace(anchor,replacement)

def write_json(path,obj):
    path.write_text(json.dumps(obj,allow_nan=False),encoding='utf-8')

def prepare(i, parent=None):
    parent=parent or D/'pools'
    d=parent/str(i)
    if d.resolve().parent!=parent.resolve():
        raise ValueError('Expected a single worker name')
    d.mkdir(exist_ok=True,parents=True)
    for folder in ('assets','native','.godot','sim','tests','profile'):
        (d/folder).mkdir(exist_ok=True)
    for p in [*G.glob('assets/*.json'),*G.glob('sim/*.gd'),G/'native/smog.dll',G/'native/smog.gdextension',G/'.godot/extension_list.cfg']:
        shutil.copyfile(p,d/p.relative_to(G))
    for name in MAPS:
        for p in (G/'assets'/name).rglob('*.json'):
            out=d/p.relative_to(G)
            out.parent.mkdir(exist_ok=True,parents=True)
            shutil.copyfile(p,out)
    shutil.copyfile(D/'arena.gd',d/'arena.gd')
    shutil.copyfile(D/'air_support.gd',d/'air_support.gd')
    risk=G/'tests/frontage_score.gd'
    if risk.is_file(): shutil.copyfile(risk,d/'tests'/risk.name)
    else: (d/'tests'/risk.name).unlink(missing_ok=True)
    shutil.copyfile(G/'assets/air_policy.json',d/'air_ref.json')
    (d/'project.godot').write_text('config_version=5\n[application]\nconfig/name="LargeArena"\n[threading]\nworker_pool/max_threads=2\n')
    (d/'counts.gd').write_text('''extends RefCounted
static var hits:={}
static var support_calls:=[0,0]
static var exposed_calls:=[0,0]
static var support:Array=JSON.parse_string(FileAccess.get_file_as_string("res://support.json"))
static func mark(k:String):
	hits[k]=hits.get(k,0)+1
''',encoding='utf-8')
    write_json(d/'models.json',[])
    for name,anchor,key in [
        ('approach','forecast=brain.evaluate','approach'),('doctrine','values=brain.evaluate','doctrine'),
        ('intent_policy','var obs:=observe(b,g,u,x)','intent'),('fire_position','value=brain.evaluate','fire_position'),
        ('fire_pace','value=brain.evaluate','mobile_fire'),
        ('fire_table','\treturn ClassDB.class_call_static(&"SmogKernel",&"squad_orders"','fire_selection'),
        ('fire_table','return ClassDB.class_call_static(&"SmogKernel",&"acquire"','fire_selection'),
        ('fire_table','return ClassDB.class_call_static(&"SmogKernel",&"rank_contacts"','fire_selection'),
        ('drive','\t\tvar point:=Vector2(step[0],step[1])','ground_pace'),
        ('fire_selection','var threat:=0.','fire_selection'),('ground_pace','var accel:float=1.18','ground_pace'),('group_policy','return rows[3+density][0]','group_policy'),
        ('economy','var a:=infer','economy')]:
        path=d/'sim'/f'{name}.gd'
        src=path.read_text(encoding='utf-8-sig')
        line='\t'+anchor
        indent=line[:len(line)-len(line.lstrip())]
        mark=indent+f'preload("res://counts.gd").mark("{key}")\n'
        path.write_text(once(src,line,mark+line,name),encoding='utf-8')
    # Put coefficients on the cloned picture only. Retain the live game's
    # legal target, friendly-fire and eligibility checks unchanged.
    path=d/'sim/support_target.gd'
    src=path.read_text(encoding='utf-8-sig')
    anchor='func _init(b,team:int):'
    src=once(src,anchor,'const Count=preload("res://counts.gd")\nvar side:int\n'+anchor+'\n\tside=team\n\tweights=Count.support[team]',path)
    anchor='\treturn (contacts.size()+1.'
    src=once(src,anchor,'\tCount.mark("support")\n\tCount.support_calls[side]+=1\n\tif risk: Count.exposed_calls[side]+=1\n'+anchor,path)
    write_json(d/'support.json',[SUPPORT['weights']]*2)
    path.write_text(src,encoding='utf-8')
    import opponent
    opponent.freeze(d,G)
    return d

def support(weights):
    cfg=weights.get('support',SUPPORT)
    pair=cfg['weights']
    if cfg.get('schema','support-1')!='support-1' or len(pair)!=2 or not (1.2<=pair[0]<=3.5 and .4<=pair[1]<=.99):
        raise ValueError('Support weights outside the joint search bounds')
    return pair

def install(d,weights):
    # Restore any previously overridden component omitted by this job.
    names=set(weights)-{'support'}
    manifest=d/'models.json'
    previous=set(json.loads(manifest.read_text()))
    if not (names|previous)<={p.stem for p in (G/'assets').glob('*.json')}:
        raise ValueError('Unknown policy in worker job')
    write_json(manifest,sorted(names|previous))
    for name in previous-names:
        shutil.copyfile(G/'assets'/f'{name}.json',d/'assets'/f'{name}.json')
    for name in names:
        write_json(d/'assets'/f'{name}.json',weights[name])
    write_json(manifest,sorted(names))

def execute(d,script,m,s,ticks,variant,timeout):
    if m not in MAPS or ticks<1 or not 0<=s<2**53: raise ValueError((m,s,ticks))
    target=d/'result.json'
    target.unlink(missing_ok=True)
    args=[str(engine),'--headless','--path',str(d),'--log-file',str(d/'trace.log'),'--script','res://'+script,'--',m,str(s),str(ticks),str(variant),'--sim-serial']
    r=subprocess.run(args,env=dict(os.environ,APPDATA=str(d/'profile')),capture_output=True,creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0),timeout=timeout)
    buf=(r.stdout+r.stderr).decode('utf-8','replace')
    if r.returncode or 'ERROR:' in buf or 'WARNING:' in buf or not target.is_file():
        raise RuntimeError(f'{d.name} {m} {s} {variant} exit={r.returncode}: {buf[:2000]}')
    row=json.loads(target.read_text(encoding='utf-8'))
    if row['seed']!=s or row['map']!=m or not row['native'] or row['variant']!=variant:
        raise RuntimeError(f'Unexpected result identity: {target}')
    if row['ticks']!=ticks and not (0<row['ticks']<ticks and row.get('winner',-1)>=0):
        raise RuntimeError(f'Incomplete match: {target}')
    return row

def play(d,weights,m,s,ticks,variant):
    pair=support(weights)
    install(d,weights)
    policies=[SUPPORT['weights']]*2
    policies[s%2]=pair
    write_json(d/'support.json',policies)
    row=execute(d,'arena.gd',m,s,ticks,variant,600 if variant>=3 else 180)
    if not math.isfinite(row['score']) or any(count<0 for count in row['hits'].values()):
        raise ValueError('Non-finite score or invalid model count')
    if any(r['samples']!=row['ticks']//5 or not 0<=r['penalty']<=1 for r in row['risk']):
        raise ValueError('Missing or inconsistent frontage samples')
    if variant==5 and row['initial']!=400:
        raise ValueError('Incomplete mass deployment')
    if not (row["scoring"] > 0 and 0 <= row["control"] <= 1 and
            math.isclose(row["control"],row["paid_seconds"]/max(1,row["ticks"]//5*row["scoring"]),abs_tol=1e-9)):
        raise ValueError("Incorrect paid-objective time")
    if row["first"] != -1 and row["first"] < 50:
        raise ValueError("Credited a flag before a capture was possible")
    for label, side in (("own", s%2), ("enemy", 1-s%2)):
        cost = sum(values[side] for values in row["losses"].values())
        if not math.isclose(row[label], cost, rel_tol=1e-9, abs_tol=1e-6):
            raise ValueError("Unaccounted casualties or damage")
    orders=row['orders']
    if row['blast_tick_loss']<0 or any(a>b for a,b in zip(row['impacts'],row['nukes'])):
        raise ValueError('Inconsistent loss or impact accounting')
    if orders['artillery'] and (not orders['artillery_accepted'] or (row['ticks']>=40 and not row['shells'][1])):
        raise ValueError('Missing scripted barrage')
    if orders['nuclear'] and (not orders['nuclear_accepted'] or row['nukes'][1]!=1 or
                              (row['ticks']>=max(45,ticks-85)+40 and row['impacts'][1]!=1)):
        raise ValueError(f'Missing scripted strike: {orders}')
    if row['ticks']==ticks and (orders['artillery']!=(variant>=3) or orders['nuclear']!=(variant>=4)):
        raise ValueError('Scenario did not exercise its scheduled skills')
    row['count_version']=3
    return row

def play_air(d,m,seed,ticks,scenario,blue=None,red=None,timeout=900):
    """Play both policies together. Keep the same land and economy baseline."""
    if scenario not in SCENARIOS: raise ValueError(scenario)
    install(d,{})
    sides=[blue or {},red or {}]
    ref=json.loads((d/'air_ref.json').read_text(encoding='utf-8-sig'))
    heads=[w.get('air_policy',ref)['weights'] for w in sides]
    if any(len(v)!=185 or not all(math.isfinite(x) and abs(x)<=8 for x in v) for v in heads):
        raise ValueError('Expected two air-sector-3 policies of length 185')
    write_json(d/'air_trial.json',heads)
    write_json(d/'support.json',[support(w) for w in sides])
    row=execute(d,'air_support.gd',m,seed,ticks,scenario,timeout)
    if any(len(row[k])!=2 for k in ('score','hits','metrics','risk')) or not all(map(math.isfinite,row['score'])):
        raise RuntimeError('Invalid paired air evaluation')
    if any(r['samples']!=row['ticks']//5 or not 0<=r['penalty']<=1 for r in row['risk']):
        raise RuntimeError('Missing or inconsistent frontage samples')
    return row
if __name__=='__main__':
    import sys
    d=prepare('probe')
    start=time.time()
    print(play(d,{},'moscow',112223,int(sys.argv[1]),int(sys.argv[2])),time.time()-start)
