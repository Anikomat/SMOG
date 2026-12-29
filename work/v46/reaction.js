// Resolve both sides' incoming direct hits on the following movement tick.
// No attacker position is retained for unobserved fire.
function noteAttack(u,source,damage){
 if(!source||u.hp<=0||damage<=0||u.g.routed||u.g.task==='retreat')return;
 if(u.response?.kind==='evade'||sim.t<(u.respondAfter||0))return;
 if(!u.incoming||damage>u.incoming.damage)
  u.incoming={source:source.spotted?source:null,damage,time:sim.t}
}
function canAnswer(u,v){
 return combat(u)&&v?.spotted&&v.hp>0&&!inRiver(u.x,u.y)&&
  isFinite(answerDelay(u,v))&&validFire(u,v)
}
function coverStep(u,threat){
 const s=u.g.s,home=bases[s];
 if(!u.cell||u.cell.wet)return null;
 let best=null,score=-Infinity;
 for(const n of u.cell.nb){
  if(!roomAt(s,n)||!clear(u,n))continue;
  const back=D(u,home)-D(n,home);
  const gain=threat?D(n,threat)-D(u,threat):back;
  const cover=n.t===2||n.t===3;
  if(gain<(cover?0:4))continue;
  const value=gain+.35*back+(cover?10:0)+(n.link===s?5:0)-
   (occupants[s].get(n)?.size||0)*6;
  if(value>score){score=value;best=n}
 }
 return best
}
function selfDefense(u){
 const hit=u.incoming;u.incoming=null;
 const g=u.g;
 if(g.routed||g.task==='retreat'||g.waiting){u.response=null;return false}
 let r=u.response;
 if(hit&&sim.t-hit.time<1&&!r){
  const v=hit.source?.spotted&&hit.source.hp>0?hit.source:null;
  const answer=canAnswer(u,v);
  const fragile=u.hp<=u.type.hp*.35||u.hp<=hit.damage*1.6;
  const step=(!answer||fragile)?coverStep(u,v):null;
  if(step){
   r={kind:'evade',step,until:sim.t+Math.min(6,1+D(u,step)/Math.max(1,u.type.speed*factor(u.k,step.t)))};
   u.path=[step];u.dest=null;u.diversion=null;u.parkedFor=null;
   if(u.column){u.column.leg=-1;u.column.done=false}
   u.target=null
  }else if(answer){
   r={kind:'return',source:v,until:sim.t+clamp(answerDelay(u,v)+.5,.8,3.2)};
   u.target=v
  }
  u.fireStep=null;u.fireMark=null;
  u.response=r;u.respondAfter=sim.t+(step?7:1.6)
 }
 if(!r)return false;
 if(r.kind==='return'){
  if(sim.t<r.until&&canAnswer(u,r.source))return true;
  u.response=null;return false
 }
 if(sim.t<r.until){
  if(r.rest)return true;
  if(u.cell===r.step||roomAt(g.s,r.step)){
   const joining=u.spawn;
   u.path=[r.step];march(u);u.spawn=joining;
   if(!u.blocked){
    if(!u.path.length){r.rest=true;r.until=sim.t+.8}
    return true
   }
  }
 }
 u.response=null;u.path=[];u.dest=null;u.blocked=false;
 return false
}
