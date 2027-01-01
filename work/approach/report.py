"""Render a portable local comparison page from the checked rollouts."""
from verify import *
import random
NAMES=dict(valley='旷野平原',basin='霜脊盆地',west='西城街垒',lake='东湖林线')
LABELS=[
 ('moving_with_fire_pct','同班有人前进、有人停下射击','%'),
 ('stationary_fire_pct','停稳后开火的占比','%'),
 ('member_cover_pct','接敌步兵在森林或城镇','%'),
 ('tight','班组相距不足 100 米','%'),
 ('exposed','可见、无掩体且未交火','%'),
 ('uncovered','移动中被看到且无掩体','%'),
 ('p90_streak','连续暴露时长的第 90 百分位','秒'),
 ('first_cap','首次拿下中立点','秒'),
 ('advance_ratio','向目标前进的路程占比','%'),
 ('captures','结束时占有的中立点','个'),
 ('loss','双方累计战损','$')]
def detail(pairs, rng):
    out=[]
    for k,n,unit in LABELS:
        base=[a[k] for a,b in pairs]
        test=[b[k] for a,b in pairs]
        changes=[b-a for a,b in zip(base,test)]
        groups=[[b[k]-a[k] for a,b in pairs if a['map']==m] for m in MAPS]
        groups=[g for g in groups if g]
        samples=sorted(sum(sum(rng.choices(g,k=len(g))) for g in groups)/len(test) for _ in range(3000))
        out.append(dict(key=k,name=n,unit=unit,old=mean(base),new=mean(test),delta=mean(changes),
                        low=samples[75],high=samples[2924],up=sum(d>0 for d in changes),down=sum(d<0 for d in changes)))
    return out

def build(partial=False):
    rng=random.Random(55684)
    a=load('oldFinal')['rows']
    b=load('newFinal')['rows']
    assert len(a)==len(b)==32 and all((x['seed'],x['map'])==(y['seed'],y['map']) and x['first_cap']>0 and y['first_cap']>0 for x,y in zip(a,b))
    fixed={}
    for key in ['all',*MAPS]:
        pairs=[(x,y) for x,y in zip(a,b) if key=='all' or x['map']==key]
        fixed[key]=dict(rows=detail(pairs,rng),count=len(pairs))
    matches=[]
    for tag,title in [('long6','调试局'),('new16','第一批换边'),('final16','交付前换边')]:
        if tag=='final16' and partial: continue
        trial=load(tag)
        for i,p in enumerate(trial['pairs']):
            rows=trial['rows'][2*i:2*i+2]
            assert all(r['winner']>=0 and r['team']==j and r['seed']==p['seed'] for j,r in enumerate(rows))
            margins=[r['stats'][j]['vp']-r['stats'][1-j]['vp'] for j,r in enumerate(rows)]
            assert p['vp']==mean(margins)
            matches.append(dict(stage=title,delta=p['vp'],loss=p['loss'],sides=margins,seed=int(p['seed']),
                                map=p['map'],wins=sum(r['winner']==r['team'] for r in rows)))
    rpt=dict(fixed=fixed,names=NAMES,matches=matches)
    path=HERE/'components.json'
    if path.is_file():
        grouping=read(path)
        assert grouping['model']==sha(ROOT/'godot/assets/approach.json')
        compare_runs=grouping['groups']
        for key,records in [('old',a),('all',b)]:
            assert compare_runs[key]['count']==len(records)
            for metric in ('moving_with_fire_pct','stationary_fire_pct','member_cover_pct','uncovered','loss'):
                assert round(mean(r[metric] for r in records),4)==compare_runs[key]['stats'][metric]
        rpt['components']={tag:value['stats'] for tag,value in compare_runs.items()}
    fmt=(HERE/'review.tpl').read_text(encoding='utf-8')
    output=ROOT/'outputs/行军与掩护回测.html'
    output.parent.mkdir(parents=True,exist_ok=True)
    output.write_text(fmt.replace('[[RESULTS]]',json.dumps(rpt,ensure_ascii=False,separators=(',',':'))),encoding='utf-8')
    write(HERE/'comparison.json',rpt)
    print('matched',len(a),'games',2*len(matches),'wins',sum(p['wins'] for p in matches),'paired vp',mean(p['delta'] for p in matches))
if __name__=='__main__': build('--partial' in sys.argv)
