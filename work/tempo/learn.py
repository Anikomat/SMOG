"""Bounded local fine tuning. Candidates stay separate from live assets."""
import sys, os
from pathlib import Path
HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[1]
BASE=HERE/'before/assets'
sys.path.insert(0,str(ROOT/'work/doctrine'))
task=sys.argv[1]
sys.argv=sys.argv[:1]
from prime import ppo,batch
import train as rot
from joint import sim,args,load,preferences,contrast,update,read,np,save,Scorer,stats,RNG
RUN=HERE/task
RUN.mkdir(exist_ok=True)
args.workers=6
args.timeout=300
for g,s in [(ppo.RNG,612267),(RNG,621104)]:
    g.bit_generator.state=np.random.default_rng(s).bit_generator.state

def ground():
    split = task=='specialists'
    if split: args.workers=8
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
    # A second, conservative selection pass can freeze the other heads.
    # Reuse the gradients from training. All evaluation seeds here are fresh.
    if split:
        import copy
        trained=read(HERE/'ground/candidate.json')
        for name,keys in [('group',['mission']),('mobilization',['dispatch','mix']),
                          ('squad',['tactics']),('joint',['mission','dispatch','mix','tactics'])]:
            model=copy.deepcopy(base)
            model.update(run='tempo01-'+name,round=trained['round'])
            for key in keys:
                x = model[key]['squad'] if key=='tactics' else model[key]
                y = trained[key]['squad'] if key=='tactics' else trained[key]
                for old,new in zip(x,y):
                    for k in ('w','b'):
                        old[k]=np.round(.75*np.array(old[k])+.25*np.array(new[k]),7).tolist()
            stage(model)
            d,_=duel(8360000,16,660)
            maps,_=duel(8360500,4,850,True)
            fitness=.55*d['margin']+.45*maps['margin']+.002*(maps['losses'][1]-maps['losses'][0])
            log['epochs'].append(dict(head=name,selection=d,maps=maps,fitness=fitness))
            log['tuning']+=d['games']+maps['games']
            if fitness>best:
                best=fitness
                log['chosen']=name
                save(RUN/'candidate.json',model)
            save(RUN/'progress.json',log)
            print('partial update',name,d['margin'],maps['margin'],fitness,flush=True)
    for branch in range(0 if split else 2):
        squad=ppo.Actor(0,[.00072,.00042][branch])
        load(squad,base['tactics']['squad'])
        value=ppo.Actor(0,.008)
        actors=[Scorer(lr*(1-.35*branch)) for lr in (.001,.0015,.0009)]
        critics=[Scorer(.008) for _ in actors]
        for a,k in zip(actors,['dispatch','mix','mission']): load(a,base[k])
        for _ in range(8+branch*4): preferences(actors[1])
        def current():
            return dict(schema='combined1',run='tempo01',round=base['round']+1,
                dispatch=actors[0].model(0)['layers'],mix=actors[1].model(0)['layers'],
                mission=actors[2].model(0)['layers'],tactics=dict(base['tactics'],squad=squad.export()))
        stage(current())
        for i in range(4):
            seed=8210000+branch*5000+i*200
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
                d,_=duel(8230000,12,640)
                maps,_=duel(8231000,4,800,True)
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
    for name,s,n,t,real in [('validation',8240100,24,750,False),('maps',8240200,8,1000,True)]:
        d,rows=duel(s+(150000 if split else 0),n,t,real)
        save(RUN/(name+'.json'),rows)
        log[name]=d
        print(name,d['margin'],d['wins'],d['losses'],flush=True)
    d=log['validation']
    log['passed']=bool(d['margin']>0 and d['lead']*2+d['tie']>=d['games'] and
        d['mixes']>=6 and d['expanded']>0 and d['flanks'][0]>0 and min(d['gates'])>0 and
        sum(d['support'][5:8])>=.035*d['orders'] and log['maps']['margin']>0 and
        log['maps']['losses'][0]<=1.08*log['maps']['losses'][1])
    save(RUN/'report.json',log)

if task in ('ground','specialists'): ground()
def rotation():
    rot.HERE=RUN
    old=BASE/'rotation_net.json'
    base=read(old)
    actor=rot.Network(.0007)
    load(actor,base['layers'])
    critic=rot.Network(.007)
    log=dict(training=0,tuning=0,epochs=[])
    best=-np.inf
    path=RUN/'current.json'
    candidate=RUN/'candidate.json'
    for ep in range(1,7):
        save(path,actor.model(base['epoch']+ep-1))
        rows,data=rot.roll(path,7130000+ep*100,30,'train',3)
        counts,delta=rot.improve(actor,critic,data)
        log['training']+=len(rows)
        item=dict(epoch=ep,heads=counts.tolist(),error=delta,train=rot.mean(rows))
        if ep%2==0:
            save(path,actor.model(base['epoch']+ep))
            dev,_=rot.roll(path,7140000,20,'dev',3)
            log['tuning']+=len(dev)
            score=rot.mean(dev)
            probes=rot.probes(actor)
            item.update(dev=score,probes=probes)
            if score['score']>best and all(a<.5<min(b,c) for a,b,c in probes):
                best=score['score']
                log['chosen']=ep
                save(candidate,actor.model(base['epoch']+ep))
        log['epochs'].append(item)
        save(RUN/'progress.json',log)
        print('rotation',ep,counts,'dev',item.get('dev',{}).get('score'),flush=True)
    if not np.isfinite(best): raise RuntimeError('no responsive rotation network')
    parent,_=rot.roll(old,7150000,60,'dev',3)
    after,_=rot.roll(candidate,7150000,60,'dev',3)
    save(RUN/'holdout.json',dict(before=parent,after=after))
    x,y=rot.mean(parent),rot.mean(after)
    wins=sum(a['score']>b['score'] for a,b in zip(after,parent))
    ties=sum(a['score']==b['score'] for a,b in zip(after,parent))
    log.update(before=x,after=y,validation=len(parent),wins=wins,ties=ties,
        passed=y['score']>x['score'] and wins*2+ties>=len(parent) and
        y['casualties']<=x['casualties']*1.05 and y['returns']>=x['returns']*.95)
    save(RUN/'report.json',log)
    print('rotation holdout',wins,ties,x['score'],y['score'],log['passed'])

def posture():
    net=ppo.Actor(0,.0006)
    initial=read(BASE/'doctrine.json')
    load(net,initial['layers'])
    for i in range(180):
        x,y=batch(240)
        net.backward((net.forward(x)-y)/len(x))
    out=dict(schema='posture1',layers=net.export())
    save(RUN/'candidate.json',out)
    x,y=batch(6000)
    def error(weights):
        load(net,weights['layers'])
        return float(np.abs(net.forward(x)-y).mean())
    old,new=error(initial),error(out)
    save(RUN/'report.json',dict(training=180*240,validation=len(x),before=old,after=new,passed=new<old))
    print('posture held-out MAE',old,new)

if task=='rotation': rotation()
if task=='posture': posture()
