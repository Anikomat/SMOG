"""PPO fine-tuning with scripted operational orders and six separate advantages."""
from prime import ppo,np,save,HERE
import json,argparse
ppo.HERE=HERE
ppo.args=argparse.Namespace(workers=12)
model=json.loads((HERE/"original_tactics.json").read_text())
actor=ppo.Actor(0,.002)
critic=ppo.Actor(0,.009)
for i,layer in enumerate(model["squad"]):
    actor.params[2*i][:]=np.asarray(layer["w"]).reshape(actor.params[2*i].shape)
    actor.params[2*i+1][:]=layer["b"]
def summary(rows):
    return {k:np.mean([r[k] for r in rows],axis=0).tolist() for k in ("score","damage","points","casualties","shell","lanes","roles","supply","assists")}
def score(res):
    return res["score"]+.01*res["shell"]-.13*res["casualties"]+.3*res["points"]+.003*res["supply"]
def test(file):
    return summary(ppo.roll(file,2250000,72,"exercise")[0])
current=HERE/"roles_current.json"
best=HERE/"roles_best.json"
top=-np.inf
history=[]
for i in range(1,13):
    model.update(epoch=i-1,squad=actor.export())
    save(current,model)
    rows,data=ppo.roll(current,2100000+i*72,72,"drill")
    counts,err=ppo.update(0,actor,critic,data)
    record=dict(epoch=i,samples=counts.tolist(),error=err,train=summary(rows))
    if i%3==0:
        model.update(epoch=i,squad=actor.export())
        save(current,model)
        dev=summary(ppo.roll(current,2200000,48,"exercise")[0])
        record["dev"]=dev
        if score(dev)>top:
            top=score(dev)
            save(best,model)
    history.append(record)
    save(HERE/"roles_progress.json",history)
    print(i,counts,record.get("dev",""),flush=True)
report=dict(epoch=json.loads(best.read_text())["epoch"],before=test(HERE/"original_tactics.json"),after=test(best))
save(HERE/"roles_report.json",report)
print(report,flush=True)
