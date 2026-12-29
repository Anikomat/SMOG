"""Evaluate one frozen stack with the production simulation and side swaps.

python work/tempo/assess.py evaluate   # stage eligible heads, leave game untouched
python work/tempo/assess.py publish    # after accepting a verified result
python work/tempo/assess.py verify     # replay one mirror, test installed loading
"""
import hashlib, json, os, shutil, subprocess, sys
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
from statistics import mean

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
GAME = ROOT/'godot'
EXE = ROOT/'work/engine/Godot_v4.5.1-stable_win64_console.exe'
OLD, NEW, LIVE = HERE/'before/assets', HERE/'proposed', GAME/'assets'
FILES = ['air_policy.json','validated_ai.json','rotation_net.json','doctrine.json']
MAPS = ['valley','basin','west','lake']
MOBILIZATION='--mobilization' in sys.argv
if MOBILIZATION: NEW=HERE/'mobilization'
REPORT = HERE/('matches-mobilization.json' if MOBILIZATION else 'matches.json')
VERIFIED = HERE/('verified-mobilization.json' if MOBILIZATION else 'verified.json')
DUEL = HERE/('duel-mobilization' if MOBILIZATION else 'duel')

def read(file):
    return json.loads(file.read_text(encoding='utf-8'))

def write(file, content):
    file.parent.mkdir(exist_ok=True,parents=True)
    temp = file.with_suffix(file.suffix+'.tmp')
    temp.write_text(json.dumps(content,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    temp.replace(file)

def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def models(folder):
    return {f:digest(folder/f) for f in FILES}

def rules():
    files = [*sorted((GAME/'sim').glob('*.gd')), GAME/'tests/economy_arena.gd',
             GAME/'tests/tempo_duel.gd', LIVE/'personnel.json', LIVE/'scenario.json',
             *sorted((LIVE/'winter').glob('*/map.json'))]
    return hashlib.sha256(''.join(digest(f) for f in files).encode()).hexdigest()

def stage():
    if models(OLD)!=models(LIVE):
        raise RuntimeError('active policy differs from training base')
    NEW.mkdir(exist_ok=True)
    for f in FILES: shutil.copyfile(OLD/f,NEW/f)
    if MOBILIZATION:
        result=read(HERE/'specialists/report.json')
        if not result['passed'] or result['chosen']!='mobilization': raise RuntimeError('not eligible')
        shutil.copyfile(HERE/'specialists/candidate.json',NEW/'validated_ai.json')
        return ['specialists']
    selected=[]
    land='ground'
    for key,file in [(land,'validated_ai.json'),('rotation','rotation_net.json'),('posture','doctrine.json')]:
        if read(HERE/key/'report.json')['passed']:
            selected.append(key)
            shutil.copyfile(HERE/key/'candidate.json',NEW/file)
    policy=read(OLD/'air_policy.json')
    if read(HERE/'air/report.json')['passed']:
        selected.append('air')
        policy=dict(read(HERE/'air/candidate.json'),economy=policy['economy'])
    economic=read(HERE/'economy/report.json')
    if economic['passed'] and economic['vsLive']['vp']>=0:
        subprocess.run(['node','work/economy/train.cjs','--tempo','--check'],check=True,cwd=ROOT)
        selected.append('economy')
        policy['economy']=read(HERE/'economy/run/candidate.json')
    if 'air' in selected or 'economy' in selected:
        write(NEW/'air_policy.json',policy)
    if not selected: raise RuntimeError('no eligible heads')
    return selected

def runner(item):
    i,jobs=item
    folder=DUEL/str(i)
    folder.mkdir(parents=True,exist_ok=True)
    inp,out=folder/'input.json',folder/'output.json'
    write(inp,jobs)
    write(out,[])
    cmd=[str(EXE),'--headless','--path',str(GAME),'--log-file',str(folder/'test.log'),
         '--script','tests/tempo_duel.gd','--quit-after','2','--',inp.as_posix(),out.as_posix()]
    res=subprocess.run(cmd,env=dict(os.environ,APPDATA=str(folder)),capture_output=True,timeout=900,
                       creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0))
    data=res.stdout+res.stderr
    if res.returncode or b'ERROR:' in data: raise RuntimeError(data[-1700:])
    result=read(out)
    assert len(result)==len(jobs)
    for job,row in zip(jobs,result):
        assert row['seed']==job['seed'] and row['minCash']>=0
        assert all(x['calls'] and x['ledger']<=.01 for x in row['stats'])
        assert row['winner'] in (0,1) or row['tick']==job['ticks']<7500
    return result

def fixtures():
    return [dict(map=m,seed=8711429+37*j+10000*r,small=False,damaged=False,cash=2160,
                 income=income,ticks=7800,trace=True,teams=[(NEW if s==k else OLD).as_posix() for s in (0,1)])
            for r,income in enumerate((1,.75)) for j,m in enumerate(MAPS) for k in (0,1)]

def rate(rows):
    def margin(key):
        return [r['stats'][i%2][key]-r['stats'][1-i%2][key] for i,r in enumerate(rows)]
    score=margin('vp')
    return dict(games=len(rows),wins=sum(i%2==r['winner'] for i,r in enumerate(rows)),
                vp=mean(score),quality=mean(margin('quality')),loss=mean(margin('loss')),
                pairs=[mean(score[i:i+2]) for i in range(0,len(rows),2)],
                min_cash=min(r['minCash'] for r in rows),
                max_ledger=max(x['ledger'] for r in rows for x in r['stats']))

def pairs(report):
    jobs=fixtures()
    if report['old']!=models(OLD) or report['new']!=models(NEW) or report['rules']!=rules():
        raise RuntimeError('archived inputs have changed')
    if report['fixtures']!=[{k:v for k,v in j.items() if k!='teams'} for j in jobs]:
        raise RuntimeError('scenario changed')
    return jobs

def evaluate():
    selected=stage()
    jobs=fixtures()
    report=dict(old=models(OLD),new=models(NEW),rules=rules(),selected=selected,
                fixtures=[{k:v for k,v in j.items() if k!='teams'} for j in jobs])
    print('staged',selected,'full matches',len(jobs),flush=True)
    rows=[]
    with ThreadPoolExecutor(max_workers=8) as pool:
        for i,result in enumerate(pool.map(runner,enumerate([[j] for j in jobs]))):
            rows.append(result[0])
            print(i+1,jobs[i]['map'],jobs[i]['income'],result[0]['tick'],flush=True)
    pairs(report)
    total=rate(rows)
    report.update(total=total,standard=rate(rows[:8]),reduced=rate(rows[8:]),rows=rows)
    report['passed']=total['wins']>=9 and total['vp']>0 and sum(x>0 for x in total['pairs'])>=4
    write(REPORT,report)
    print(total,report['passed'],flush=True)

def replay():
    """The slow replay can run while other pairs are still playing."""
    evidence=dict(old=models(OLD),new=models(NEW),rules=rules())
    with ThreadPoolExecutor(max_workers=2) as p:
        evidence['rows']=[row[0] for row in p.map(runner,[('repeat0',[fixtures()[0]]),('repeat1',[fixtures()[1]])])]
    write(DUEL/'replay.json',evidence)
    return evidence

def loading():
    control=dict(fixtures()[0],ticks=760,teams=[LIVE.as_posix()]*2)
    with ThreadPoolExecutor(max_workers=2) as p:
        a,b=p.map(runner,[('control',[control]),('production',[dict(control,live=True)])])
    if a!=b: raise RuntimeError('production and per-side loading differ')

def verify(report,cached=False):
    pairs(report)
    evidence=read(DUEL/'replay.json') if cached and (DUEL/'replay.json').is_file() else replay()
    if not all(report[k]==evidence[k] for k in ['old','new','rules']) or evidence['rows']!=report['rows'][:2]:
        raise RuntimeError('different results')
    loading()
    print('mirror replay and loading OK',flush=True)
    return dict(replayed=2,production_equal=True,live=models(LIVE),rules=rules(),report=digest(REPORT))

def publish():
    r=read(REPORT)
    if not r['passed'] or models(OLD)!=models(LIVE): raise RuntimeError('release guard')
    proof=verify(r,True)
    if models(OLD)!=models(LIVE): raise RuntimeError('base changed during replay')
    for f in FILES:
        if r['old'][f]!=r['new'][f]:
            tmp=LIVE/(f+'.tmp')
            shutil.copyfile(NEW/f,tmp)
            tmp.replace(LIVE/f)
    if models(LIVE)!=r['new']: raise RuntimeError('incomplete release')
    try:
        loading()
    except Exception:
        for f in FILES:
            if r['old'][f]!=r['new'][f] and digest(LIVE/f)==r['new'][f]:
                shutil.copyfile(OLD/f,LIVE/f)
        raise
    write(VERIFIED,dict(proof,live=models(LIVE)))
    print('installed',r['selected'])

def record():
    """Pin the verified game assets along with the pace and comparison results."""
    manifest=dict(label='Tempo 01',live=models(LIVE),rules=rules(),clock_source=digest(GAME/'view/main.gd'),
                  parent=models(OLD),published=[],series={})
    for tag in ('','-mobilization'):
        path=HERE/('matches'+tag+'.json')
        data=read(path)
        verified=read(HERE/('verified'+tag+'.json'))
        if (data['rules']!=manifest['rules'] or verified['rules']!=manifest['rules']
                or verified['report']!=digest(path) or not verified['production_equal']):
            raise RuntimeError('missing verification')
        manifest['series'][path.name]=dict(result=data['total'],digest=digest(path),passed=data['passed'])
        if data['new']==manifest['live']:
            if not data['passed'] or verified['live']!=manifest['live']:
                raise RuntimeError('unverified promotion')
            manifest['published']=data['selected']
    if not manifest['published'] and manifest['live']!=manifest['parent']:
        raise RuntimeError('unrecognized game assets')
    write(HERE/'checkpoint.json',manifest)
    print(manifest['label'],manifest['published'] or 'retain incumbent weights')

if __name__=='__main__':
    action=sys.argv[1]
    if action=='evaluate': evaluate()
    elif action=='publish': publish()
    elif action=='replay': replay()
    elif action=='record': record()
    elif action in ('verify','confirm'): write(VERIFIED,verify(read(REPORT),action=='confirm'))
    else: raise ValueError(action)