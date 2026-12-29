"""Build the offline review page from actual simulator logs and in-game captures."""
from lab import *
from statistics import mean
from shutil import copyfile
import hashlib
OUT=ROOT/'outputs/射击阵地'
MAPS=['valley','basin','west','lake']
LABELS=['默认平原','霜脊盆地','西城街垒','东湖林线']
TAGS=['mg','at','mechanized','tank','scout']
def copy_images():
    OUT.mkdir(exist_ok=True,parents=True)
    for folder,name in [('armor','坦克短停'),('infantry','反坦克手'),('mobile','行进换位')]:
        copyfile(HERE/'render'/folder/'opening.png',OUT/(name+'.png'))
    for folder,source,name in [('armor','tank','炮塔选位'),('infantry','at','单兵选位'),('mobile','mobile','移动射击')]:
        copyfile(HERE/'render'/folder/(source+'.png'),OUT/(name+'.png'))
def results(name):
    raw=read(HERE/'runs'/name/'report.json')
    s=raw['stats']
    m={'stats':s,'maps':[],'pairs':raw['pairs']}
    assert s['games']==s['complete'] and s['games']==len(raw['rows'])
    assert all(a['run']=='position-03' and min(r['ledger'] for r in a['stats'])>=0 for a in raw['rows'])
    for i,row in enumerate(raw['rows']):
        t=row['team']
        assert row['inferences'][t]>0 and row['inferences'][1-t]==0
        order=[t,1-t]
        pair=m['pairs'][i//2]
        pair.setdefault('games',[]).append(dict(side=t,won=row['winner']==t,tick=row['tick'],
            money=[row['stats'][j]['cash'] for j in order],vp=[row['stats'][j]['vp'] for j in order],
            loss=[row['stats'][j]['loss'] for j in order],held=[row['stats'][j]['held'] for j in order],
            trace=[[p['ticks']]+[p['sides'][j]['vp'] for j in order] for p in row['checkpoints']]))
    for tag,label in zip(MAPS,LABELS):
        pairs=[p for p in m['pairs'] if p['map']==tag]
        rows=[r for r in raw['rows'] if r['map']==tag]
        m['maps'].append(dict(name=label,code=tag,n=len(rows),wins=sum(r['winner']==r['team'] for r in rows),
            vp=mean(q['vp'] for q in pairs),loss=mean(q['loss'] for q in pairs),held=mean(q['held'] for q in pairs)))
    return m

def wave_data():
    result=[]
    for n in [200,1000,2000]:
        logs=[read(HERE/f'performance/{tag}{n}.json') for tag in ('original','proposal')]
        assert all(len(q)==40 for q in logs)
        assert logs[0][1][5:10]==logs[1][1][5:10]
        if n==200: assert all(a[5:]==b[5:] for a,b in zip(*logs))
        result.append(dict(size=n, count=[max(r[5] for r in t[5:]) for t in logs],
                           inference=[max(r[6] for r in t[5:]) for t in logs],
                           slow=[max(r[1] for r in t)/1000 for t in logs]))
    return result

def data(preview=False):
    p=read(HERE/'replay.json')
    choice=read(HERE/'selection.json')
    assert p['discrepancies']==0 and p['rollout_mismatches']==0
    shot=read(HERE/'movie.json')
    decisions=read(HERE/'details.json')
    record=[]
    for pair,film in zip(decisions['pairs'],shot['tapes']):
        for actual,old in zip(pair,film):
            assert all(old[k]==actual[k] for k in ('start','samples','marks','shots'))
        d=pair[1]['decision']
        assert d['selected']==max(range(len(d['options'])),key=lambda i:d['options'][i]['value'])
        for opt in d['options']:
            opt['inputs']=dict(zip(decisions['features'],opt.pop('features'),strict=True))
        record.append(d)
    assert len(record)==3
    movie=OUT/'选位对照.mp4'
    assert hashlib.sha256(movie.read_bytes()).hexdigest()==shot['sha']
    pair=read(HERE/'runs/both/report.json')
    assert len(pair)==4 and all(min(r['inferences'])>0 for r in pair)
    info={'model':choice['run'],'epoch':choice['epoch'],'training':choice['training'],'tunes':choice['dev']['n'],
        'examples':read(HERE/'fit.json')['examples'],'drills':p,'before':results('tournament'),
        'waves':wave_data(),'decisions':record,'movie':[dict(start=arms[0]['start'],off=arms[0]['shots'],on=arms[1]['shots']) for arms in shot['tapes']],
        'both':[[r['map'],r['inferences'],r['orders']] for r in pair],
        'checks':{'replay':p['n'],'predictions':len(read(HERE/'parity.json'))}}
    if not preview:
        info['release']=results('release')
        info['cost']=read(HERE/'cost.json')['stats']
        r=info['release']['stats']
        assert r['games']==16
    return info
if __name__=='__main__':
    preview='--preview' in sys.argv
    copy_images()
    info=data(preview)
    text=(HERE/'template.html').read_text(encoding='utf8')
    assert text.count('/*DATA*/')==1
    html=text.replace('/*DATA*/',json.dumps(info,ensure_ascii=False,separators=(',',':'),allow_nan=False))
    out=(HERE/'preview.html') if preview else (OUT/'训练回测.html')
    if preview:
        html=html.replace('<head>',f'<head><base href="{OUT.as_uri()}/">')
    else:
        write(OUT/'回测数据.json',info)
    out.write_text(html,encoding='utf8')
    print(out,len(html))
