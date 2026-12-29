"""Small on-policy PPO run in the current Godot game, plus paired untrained holdouts."""
from pathlib import Path
import argparse,os,sys,time,json,shutil,importlib.util,collections
from types import SimpleNamespace
here=Path(__file__).resolve().parent
root=here.parents[1]
spec=importlib.util.spec_from_file_location("mobilize",here.parent/"mobilization/train.py")
sim=importlib.util.module_from_spec(spec)
spec.loader.exec_module(sim)
from train_command import Scorer,update,save,np,RNG
parser=argparse.ArgumentParser()
parser.add_argument('folder')
parser.add_argument('--workers',type=int,default=7)
parser.add_argument('--steps',type=int,default=320)
parser.add_argument('--epochs',type=int,default=4)
parser.add_argument('--batch',type=int,default=18)
parser.add_argument('--eval',type=int,default=18)
parser.add_argument('--first',type=int,default=3214800)
parser.add_argument('--test',type=int,default=0)
parser.add_argument('--maps',action='store_true')
parser.add_argument('--rate',nargs=3,type=float,default=[.0012,.0028,.0009])
opt=parser.parse_args()
exp=here/opt.folder
exp.mkdir(exist_ok=True,parents=True)
sim.HERE=exp
live=root/'godot/assets/validated_ai.json'
base=exp/'baseline.json'
if not base.exists():shutil.copyfile(live,base)
starting=json.loads(base.read_text(encoding='utf-8'))
sim.args=SimpleNamespace(workers=opt.workers,opponent=exp,joint=True,command=exp/'mission.json',squad=exp/'tactics.json',horizon=opt.steps,arena='maps' if opt.maps else 'arena',timeout=1200)
save(exp/'tactics.json',starting['tactics'])
save(exp/'initial.json',dict(schema='mobilization1',dispatch=starting['dispatch'],mix=starting['mix']))
save(exp/'original_command.json',dict(schema='mission1',layers=starting['mission']))
keys=('dispatch','mix','mission')
def load(net,layers):
    for i,l in enumerate(layers):
        net.params[i*2][:]=np.asarray(l['w']).reshape(net.params[2*i].shape)
        net.params[i*2+1][:]=l['b']
def put(cfg):
    save(exp/'current.json',dict(schema='mobilization1',dispatch=cfg['dispatch'],mix=cfg['mix']))
    save(sim.args.command,dict(schema='mission1',layers=cfg['mission']))
def sample(seed,n,mode,label):
    t=time.monotonic()
    rows,train=sim.rollout(exp/'current.json',seed,n,mode)
    save(exp/(label+'_rows.json'),rows)
    events=[e for row in rows for e in row['events']]
    stats=dict(games=len(rows),seconds=round(time.monotonic()-t,2),samples=[len(x) for x in train],purchases=len(events),pairs=len({tuple(x[4:6]) for x in events}),cash=sorted({r['cash'] for r in rows}))
    for feature in ('tk','tk_people','tk_kills','mounted','housed','runs','crashes','withheld'):
        stats[feature]=round(sum(sum(r[feature]) for r in rows),2)
    if mode=='paired':
        for feature in ('scores','points','tk','tk_kills','tk_people','value','losses','served','mounted','housed'):
            stats[feature]=[round(float(np.mean([r[feature][r['team']^i] for r in rows])),4) for i in [0,1]]
        vs=np.asarray([r['scores'][r['team']]-r['scores'][1-r['team']] for r in rows])
        diff=lambda k:stats[k][0]-stats[k][1]
        stats['margin']=round(float(np.mean(vs)),4)
        stats['quality']=round(stats['margin']+.0015*(diff('value')-diff('losses'))+.20*diff('served')-.42*diff('tk'),4)
        stats['wld']=[int((vs>0).sum()),int((vs<0).sum()),int((vs==0).sum())]
        stats['paired_margin_by_budget']={str(cost):float(np.mean([d for d,r in zip(vs,rows) if r['cash']==cost])) for cost in stats['cash']}
    print(label,json.dumps(stats),flush=True)
    return train,stats

def run():
    put(starting)
    if opt.test:
        cfg=json.loads((exp/('candidate%02d.json'%opt.test)).read_text(encoding='utf-8'))
        put(cfg)
        label=('maps' if opt.maps else 'test')+'_%d_%d_%d'%(opt.test,opt.first,opt.steps)
        _,d=sample(opt.first,opt.eval,'paired',label)
        save(exp/(label+'.json'),d)
        return
    agents=[Scorer(lr) for lr in opt.rate]
    critics=[Scorer(.006) for _ in agents]
    for name,agent in zip(keys,agents):load(agent,starting[name])
    report=[]
    for epoch in range(1,opt.epochs+1):
        samples,stat=sample(opt.first+opt.batch*(epoch-1),opt.batch,'train','train%02d'%epoch)
        if any(len(s)==0 for s in samples):raise RuntimeError('empty training batch')
        record={'epoch':epoch,'data':stat}
        cfg=dict(starting,round=starting['round']+epoch,run='formation_'+opt.folder)
        for name,actor,critic,batch in zip(keys,agents,critics,samples):
            record[name]=update(actor,critic,batch)
            cfg[name]=actor.model(epoch)['layers']
            record[name]['l2']=round(float(np.linalg.norm(np.concatenate([np.asarray(a['w'])-b['w'] for a,b in zip(cfg[name],starting[name])]))),6)
        save(exp/('candidate%02d.json'%epoch),cfg)
        put(cfg)
        if opt.eval and (epoch%2==0 or epoch==opt.epochs):
            _,record['development']=sample(opt.first+5004,opt.eval,'paired','dev%02d'%epoch)
        report.append(record)
        save(exp/'learning.json',report)
        print('trained',epoch,[(k,record[k]['decisions'],record[k]['l2']) for k in keys],flush=True)
if __name__=='__main__':run()
