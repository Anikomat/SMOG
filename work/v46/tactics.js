const artilleryReload=frequency=>frequency?750/frequency:Infinity;
const fireRateText=f=>f?f+'% · '+artilleryReload(f).toFixed(1)+' 秒/炮':'停火';
// One roll per volley. A miss has a real landing point for tracers and shells.
// Rows are shooters and columns are targets in spec order.
const matchup=[
 [1, .72,.38,1.25,1.10,1.15],
 [1.28,1,.65,1.16,1.10,1.12],
 [.72,1.32,1,.88,1.18,1.15],
 [.76,.58,.30,1,1.38,1.45],
 [1.38,1.05,.60,1.10,1.25,1.18],
 [0,0,0,0,0,0]
];
function hitChance(u,v,w,d=D(u,v)){
 let t=tileAt(v);
 let distance=clamp(d/w.range);
 let chance=w.accuracy+(.5-distance)*.28;
 if(u.motion>.01)chance*=w.moving;
 if(v.motion>.01)chance*=.86;
 if(t===2||t===3)chance*=.88;
 return clamp(chance,.18,.95)
}
function volleyPower(u,w){
 return w.damage*(.95+gameRand()*.1)*(u.g.cut?.76:1)
}
function aimVolley(u,v,w){
 const moving=u.motion>.01;
 if(w.indirect){
  // Sample a uniform disk. The impact position alone determines shell damage.
  const distance=clamp((D(u,v)-60)/(u.type.range-60));
  const radius=u.type.spread*(34+24*distance)*(moving?1.5:1);
  const r=radius*sqrt(gameRand()),theta=TAU*gameRand();
  return {moving,b:P(v.x+r*cos(theta),v.y+r*sin(theta))}
 }
 if(gameRand()<hitChance(u,v,w))return {moving,miss:false,b:P(v.x,v.y)};
 const angle=Math.atan2(v.y-u.y,v.x-u.x)+(gameRand()<.5?-1:1)*(1+gameRand());
 const offset=7*(1+gameRand()*.7);
 return {moving,miss:true,b:P(v.x+cos(angle)*offset,v.y+sin(angle)*offset)}
}
function applyHit(v,power,attacker,vs,source=null){
 const t=tileAt(v),cover=t===2||t===3?.78:1;
 const damage=Math.min(v.hp,power*(vs||matchup[attacker])[v.k]*cover*(v.role==='advance'&&!v.path.length?.88:1));
 v.hp-=damage;v.g.hitLoss+=damage;v.g.contact=true;
 sim.heat=clamp(sim.heat+damage*.0027);
 if(v.k===5)v.alert=true;
 if(source)noteAttack(v,source,damage)
}
// Shells land at a fixed point, so a moving target can leave before impact.
function resolveShells(units){
 for(let q of sim.shots){
  if(!q.gun||q.landed||sim.t<q.t+q.duration)continue;
  q.landed=true;
  let victim=null,range=15;
  for(let v of units[1-q.s]){
   if(v.hp<=0)continue;
   let d=D(v,q.b);
   if(d<range){range=d;victim=v}
  }
  q.miss=!victim;
  if(victim){
   applyHit(victim,q.power,q.k);q.target=victim.k;
   q.destroyed=victim.hp<=0;if(q.destroyed)q.life=q.duration+13
  }
 }
}
// Supply trucks also withdraw proactively from nearby direct-fire threats.
function withdrawTruck(u,danger){
 let s=u.g.s,base=bases[s];
 if(u.g.task==='retreat'||u.g.routed||u.cell?.wet||!u.cell||sim.t<(u.evadeAfter||0))return false;
 let best=null,score=-Infinity,from=D(u,danger),hostile=occupants[1-s];
 for(let a of u.cell.nb){
  if(hostile.has(a)||!clear(u,a)||D(a,danger)<from-2)continue;
  for(let b of [a,...a.nb]){
   if(b===u.cell||hostile.has(b)||D(b,danger)<from+5)continue;
   let back=D(u,base)-D(b,base);
   let value=D(b,danger)+1.15*back
    +(b.t===2||b.t===3?9:0)-(occupants[s].get(b)?.size||0)*5
    +cos(u.id*11+u.g.id*37+b.id)*3;
   if(value>score){score=value;best=b===a?[a]:[a,b]}
  }
 }
 if(!best)return false;
 u.evasion={path:best,until:sim.t+4};
 u.evadeAfter=sim.t+3;
 return true
}
function avoidThreat(u){
 if(u.k!==5)return false;
 let s=u.g.s;
 if(u.g.task==='retreat'||u.g.routed){u.evasion=null;return false}
 if(u.k===5&&(u.alert||sim.ticks%3===u.g.id%3)){
  u.alert=false;
  let nearest=null,dist=145;
  for(let v of supportGrid[1-s].near(u)){
   if(!v.spotted||!combat(v)||v.hp<=0||v.g.task==='retreat'||abs(v.x-u.x)>=dist||abs(v.y-u.y)>=dist)continue;
   let d=D(v,u);if(d<dist){dist=d;nearest=v}
  }
  u.danger=nearest;
  if(nearest&&dist<Math.max(84,nearest.type.range+12))withdrawTruck(u,nearest)
 }
 let e=u.evasion;
 if(!e)return false;
 if(sim.t<e.until&&!e.path.length&&u.k===5)return true;
 if(sim.t<e.until&&e.path.length){
  u.path=e.path;u.dest=null;march(u);e.path=u.path;
  return true
 }
 u.evasion=null;u.dest=null;u.path=[];
 return false
}
// Let the truck resupply from cover while enemies still threaten the next
// waypoint. Rejoin only when the route is safe or leads away from danger.
function exposedTruckStep(u){
 const threat=u.danger;
 if(!threat?.spotted||threat.hp<=0||u.g.task==='retreat'||threat.g.task==='retreat')return false;
 const next=u.path[0],distance=D(u,threat);
 return D(next,threat)<Math.min(Math.max(90,threat.type.range+12),distance)
}
function rearPosition(u){
 let g=u.g,base=bases[g.s];
 if(u.back||g.waiting)return dry(base);
 let main=liveRole(g,'advance');
 if(!main.length)main=g.units.filter(v=>v.k!==5&&!v.spawn&&v.hp>0);
 if(!main.length)return dry(base);
 let anchor=center(main,g),distance=D(anchor,base);
 if(distance<=37)return dry(base);
 // The delivery radius is 64. Stay about two hexes behind the main body.
 let bearing=g.line.length?linePoint(g.line,.5):anchor;
 let dx=bearing.x-base.x,dy=bearing.y-base.y;
 if(D(bearing,anchor)>60){dx=bearing.x-anchor.x;dy=bearing.y-anchor.y}
 let len=Math.hypot(dx,dy)||1;
 let target=P(anchor.x-36*dx/len,anchor.y-36*dy/len);
 let start=dry(anchor),best=start,score=D(start,target);
 for(let a of start.nb)for(let b of [a,...a.nb]){
  if(occupants[1-g.s].has(b))continue;
  let v=D(b,target);
  if(v<score){best=b;score=v}
 }
 return best
}
