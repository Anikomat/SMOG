"""Bounded local fine tuning. Candidates stay separate from live assets."""
import sys, os
from pathlib import Path
HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[1]
city="--city" in sys.argv
BASE=ROOT/"godot/assets" if city else HERE/"before/assets"
sys.path.insert(0,str(ROOT/'work/doctrine'))
task="city_joint" if city else "ground"
sys.argv=sys.argv[:1]
from prime import ppo,batch

from joint import sim,args,load,preferences,contrast,update,read,np,save,Scorer,stats,RNG
RUN=HERE/task
RUN.mkdir(exist_ok=True)
args.workers=4 if city else 5
args.timeout=800
for g,s in [(ppo.RNG,19388001),(RNG,19388002)]:
    g.bit_generator.state=np.random.default_rng(s).bit_generator.state

def ground():
    sim.HERE=ppo.HERE=RUN
    ppo.args=args
    args.opponent=RUN/'parent'
    args.opponent.mkdir(exist_ok=True)
    args.command=RUN/'mission.json'
    args.squad=RUN/'squad.json'
    dep=RUN/'deployment.json'
    base=read(BASE/'validated_ai.json')
    save(args.opponent/'initial.json',dict(schema='mobilization1',dispatch=base['dispatch'],mix=base['mix']))
    save(args.opponent/'original_command.json',dict(schema='mission1',layers=base['mission']))
    save(args.opponent/'tactics.json',base['tactics'])
    def stage(bundle):
        save(args.squad,bundle['tactics'])
        save(args.command,dict(schema='mission1',layers=bundle['mission']))
        save(dep,dict(schema='mobilization1',dispatch=bundle['dispatch'],mix=bundle['mix']))
    def duel(seed,n,ticks,maps=False):
        args.arena='maps' if maps else 'arena'
        args.horizon=ticks
        rows=sim.rollout(dep,seed,n,'paired')[0]
        d=stats(rows)
        diffs=np.array([r['scores'][r['team']]-r['scores'][1-r['team']] for r in rows]).reshape(-1,2).mean(1)
        d.update(pairs=diffs.tolist(),wins=int(sum(diffs>0)),seed=seed,ticks=ticks)
        return d,rows
    log=dict(parent=base['run'],round=base['round'],training=0,tuning=0,epochs=[])
    best=-np.inf
    for branch in [1]:
        squad=ppo.Actor(0,[.00072,.00042][branch])
        load(squad,base['tactics']['squad'])
        value=ppo.Actor(0,.008)
        actors=[Scorer(lr*(1-.35*branch)) for lr in (.001,.0015,.0009)]
        critics=[Scorer(.008) for _ in actors]
        for a,k in zip(actors,['dispatch','mix','mission']): load(a,base[k])
        for _ in range(8+branch*4): preferences(actors[1])
        def current():
            return dict(schema='combined1',run='city-01-ground' if city else 'motion-01-ground',round=base['round']+1,
                dispatch=actors[0].model(0)['layers'],mix=actors[1].model(0)['layers'],
                mission=actors[2].model(0)['layers'],tactics=dict(base['tactics'],squad=squad.export()))
        stage(current())
        for i in range(4):
            seed=(25400000 if city else 19100000)+branch*5000+i*200
            rows,data=ppo.roll(args.squad,seed,36,'drill')
            counts,drift=ppo.update(0,squad,value,data)
            if not np.all(counts[:6]>0): raise ValueError('missing roles')
            stage(current())
            args.horizon=[450,600,720,800][i]
            args.arena='maps' if i in (1,3) else 'arena'
            episodes,samples=sim.rollout(dep,seed+100,18,'train')
            heads=[update(a,critics[j],samples[j],[None,preferences,contrast][j]) for j,a in enumerate(actors)]
            log['training']+=len(rows)+len(episodes)
            entry=dict(branch=branch,seed=seed,roles=counts.tolist(),drift=drift,heads=heads,arena=args.arena)
            log['epochs'].append(entry)
            stage(current())
            if i%2==1:
                d,_=duel(25560000 if city else 19160000,12,640)
                maps,_=duel(25561000 if city else 19161000,4,800,True)
                fitness=.6*d['margin']+.4*maps['margin']
                entry.update(selection=d,maps=maps,fitness=fitness)
                log['tuning']+=d['games']+maps['games']
                if fitness>best:
                    best=fitness
                    log['chosen']=len(log['epochs'])
                    save(RUN/'candidate.json',current())
            save(RUN/'progress.json',log)
            print('ground',branch,i,'train',log['training'],'dev',entry.get('fitness'),flush=True)
    stage(read(RUN/'candidate.json'))
    for name,s,n,t,real in [('validation',19200100,24,750,False),('maps',19200200,8,1000,True)]:
        d,rows=duel(s+6400000 if city else s,n,t,real)
        save(RUN/(name+'.json'),rows)
        log[name]=d
        print(name,d['margin'],d['wins'],d['losses'],flush=True)
    d=log['validation']
    log['passed']=bool(d['margin']>0 and d['lead']*2+d['tie']>=d['games'] and
        d['mixes']>=6 and d['expanded']>0 and d['flanks'][0]>0 and min(d['gates'])>0 and
        sum(d['support'][5:8])>=.035*d['orders'] and log['maps']['margin']>0 and
        log['maps']['losses'][0]<=1.08*log['maps']['losses'][1])
    save(RUN/'report.json',log)

if not city: assert (ROOT/"godot/assets/mobile_fire.json").read_bytes()==(HERE/"candidate.json").read_bytes()
ground()
