"""Build a portable post-match report, only from recorded local outcomes."""
from run import HERE,GAME,ROOT,read,write
from status import sha,sources
from pathlib import Path
import json, shutil
OUT=ROOT/'outputs/行进间射击'
def main():
    OUT.mkdir(exist_ok=True)
    for source,name in [('gunnery/render/bmp','武器对照'),('gunnery/render/brake','单兵短停'),('traverse/render/tracking','跟踪目标'),('traverse/render/probe','测距')]:
        shutil.copyfile(HERE.parent/(source+'.png'),OUT/(name+'.png'))
    test=read(HERE/'test.json')
    replay=read(HERE/'replay.json')
    assert replay['discrepancies']==0 and replay['outcomes_equal'] and replay['replayed']==test['n']
    assert test['actions']==replay['actions'] and test['hits']==replay['hits']
    tour=read(HERE/'runs/tournament/report.json')
    ground=read(HERE/'ground/report.json')
    fit=read(HERE/'fit.json')
    weapons=read(HERE/'retention.json')
    assert len(weapons)==116 and fit['selected']==72
    assert not ground['passed'] and ground['round']==163
    stats=tour['stats']
    assert stats['complete']==16==stats['games'] and min(stats['margins'])>0
    games=[]
    for r in tour['rows']:
        t=int(r['team'])
        assert r['run']==test['model'] and not r['calls'][1-t]
        assert r['minCash']>=0 and all(s['ledger']<.01 for s in r['stats'])
        games.append(dict(map=r['map'],seed=r['seed'],team=t,points=[s['vp'] for s in r['stats']],
                          net=r['stats'][t]['vp']-r['stats'][1-t]['vp'],winner=r['winner'],ticks=r['tick'],acts=r['choices'][t]))
    data=dict(weapons=weapons,test=test,train=fit['train'],dev=fit['dev']['n'],match=dict(stats=stats,games=games,pairs=tour['pairs']),
              ground={k:ground[k] for k in ['training','validation','maps','parent','round','passed','tuning']},cost=read(HERE/'cost.json')['stats'])
    prod=HERE/'runs/production/report.json'
    data['replay']={k:replay[k] for k in ['discrepancies','outcomes_equal','replayed']}
    data['accept']='生产环境复播仍在进行。'
    if prod.exists():
        z=read(prod)
        assert all(z['replays']) and len(z['rows'])==6
        data['live']=[dict(map=r['map'],seed=r['seed'],calls=r['calls'],ticks=r['tick'],score=[s['vp'] for s in r['stats']]) for r in z['rows'][2:]]
        data['accept']='用正式安装权重复播两局，结果均与候选回测逐项一致。另用四个新起局让双方都启用射击网络，全部正常结算，双方合计执行 '+format(sum(sum(r['calls']) for r in data['live']),',')+' 次决策。'
        assert sha(GAME/'assets/mobile_fire.json')==sha(HERE/'candidate.json')
        assert sha(GAME/'assets/validated_ai.json')==sha(HERE/'before/assets/validated_ai.json')
        write(HERE/'verified.json',dict(sources=sources(),checkpoint=test['model'],exact=z['replays'],games=stats['games']))
    write(OUT/'验证数据.json',data)
    page=(HERE/'report.html').read_text(encoding='utf8').replace('__DATA__',json.dumps(data,ensure_ascii=False,separators=(',',':')).replace('</','<\\/'))
    (OUT/'训练回测.html').write_text(page,encoding='utf8')
    print(OUT,len(page),data['accept'])
if __name__=='__main__': main()
