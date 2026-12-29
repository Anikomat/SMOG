"""Distil continuous local preferences from randomized game situations.
The network is called once per squad decision; all soldiers reuse its output.
"""
from pathlib import Path
import sys,importlib.util
HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[1]
spec=importlib.util.spec_from_file_location("squad_ppo",HERE.parent/"tactics/train.py")
ppo=importlib.util.module_from_spec(spec)
spec.loader.exec_module(ppo)
np,RNG,save=ppo.np,ppo.RNG,ppo.save

def batch(n):
    x=RNG.random((n,20))
    x[:,:6]=np.eye(6)[np.arange(n)%6]
    x[:,[8,9,10,11,12,19]]=x[:,[8,9,10,11,12,19]]>.5
    foot,mech,tank,scout,gun,truck,hp,ammo,column,contact,under,cover,isolated,crowd,buddy,heat,dist,road,terrain,order=x.T
    pressure=np.maximum(under,.5*contact+.5*heat)
    rear=gun+truck
    y=np.column_stack([
      .23+.39*contact+.32*crowd+.24*under-.28*column-.1*terrain, # dispersion
      .12+.29*foot+.17*scout+.26*pressure+.24*(1-hp)+.14*isolated, # cover
      .18+.42*road+.25*column+.12*(mech+tank)-.32*pressure-.24*foot, # transit speed
      .14+.48*mech+.25*tank+.16*contact+.1*(1-hp)-.28*column, # infantry cohesion
      .21+.48*rear+.19*under+.12*isolated+.19*(1-hp)-.12*scout, # exposure
      .15+.55*rear+.17*pressure+.12*isolated-.11*column, # rear echelon
      .1+.34*(mech+tank)+.18*contact+.19*under+.16*buddy-.3*column-.16*order, # fire pause
      .32+.23*gun+.27*(1-ammo)+.16*heat, # massed targets
      .12+.3*gun+.32*(1-ammo)+.14*dist-.18*order, # dispersion cost
      .12+.38*scout+.32*crowd+.18*contact+.15*terrain-.34*column, # local detour
      .21+.32*contact+.17*pressure+.15*foot+.1*cover-.23*column # firing arc
    ])
    return x,np.clip(y,0,1)

if __name__=="__main__":
    n=ppo.Actor(0,.008)
    for i in range(650):
        x,y=batch(240)
        n.backward((n.forward(x)-y)/len(x))
        if i==450: n.lr=.003
    x,y=batch(6000)
    error=np.abs(n.forward(x)-y)
    save(HERE/"preferences.json",dict(examples=650*240,mae=error.mean(axis=0).tolist(),test=len(x)))
    save(ROOT/"godot/assets/doctrine.json",dict(schema="posture1",layers=n.export()))
    print("held-out mean absolute error",error.mean())
