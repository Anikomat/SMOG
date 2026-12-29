function canEngage(u){
 let g=u.g;
 return combat(u)&&g.task==='advance'&&u.role!=='flank'&&!g.routed&&!g.waiting&&!u.spawn&&u.ammo>=.5&&u.cell&&!u.cell.wet
}
// Stay near the assigned line. On the approach only step toward the order,
// so a flank contact cannot draw the formation away from its objective.
function withinOrder(u,n,post){
 return !post||D(n,post)<=Math.max(u.k===0?52:44,D(u,post)-1)
}
function engagementRange(u,t){
 let range=0,best=0;
 for(const {spec:w} of u.weapons){
  if(w.indirect||u.ammo<w.cost)continue;
  const score=w.damage*w.vs[t.k]*w.accuracy/w.cycle;
  if(score>best){range=w.range;best=score}
 }
 return range
}
function firingPosition(u,post){
 if(!canEngage(u))return post;
 const g=u.g;let range=u.type.range;
 const reserve=g.autoFront&&g.sector>=frontWidth;
 let t=u.target?.spotted&&u.target.hp>0?u.target:null;
 if(!t){
  let nearest=range+(reserve?16:46);
  for(let v of supportGrid[1-g.s].near(u)){
   if(!v.spotted||v.hp<=0||v.g.routed||v.g.task==='retreat'||abs(v.x-u.x)>=nearest||abs(v.y-u.y)>=nearest)continue;
   let d=D(v,u);
   if(d>=nearest)continue;
   nearest=d;t=v
  }
 }
 if(!t)return post;
 range=engagementRange(u,t);
 if(!range)return post;
 const ideal=Math.min(u.type.ideal,range*.92);
 const d=D(u,t),inRange=d<range;
 if(D(u,post)>52&&(post.x-u.x)*(t.x-u.x)+(post.y-u.y)*(t.y-u.y)<=0)return post;
 if(inRange&&d<=ideal+2&&validFire(u,t))return u.cell;
 let best=null,score=Infinity;
 for(let n of u.cell.nb){
  if(!roomAt(g.s,n)||!withinOrder(u,n,post)||!clear(u,n))continue;
  const next=D(n,t);
  if(next>=d-1||next<ideal-12)continue;
  const cover=n.t===2||n.t===3;
  let value=abs(next-ideal)+.22*D(n,post)+(occupants[g.s].get(n)?.size||0)*12+Math.min(25,D(n,post)*.12)-(cover?(u.k===0?10:2):0);
  if(value<score){score=value;best=n}
 }
 return best||(inRange?u.cell:post)
}
