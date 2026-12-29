// Capacity applies to friendly stops, never to transit.
const stopLimit=3;
function roomAt(s,n){
 return !occupants[1-s].has(n)&&(occupants[s].get(n)?.size||0)<stopLimit
}
function claim(counts,n){counts.set(n,(counts.get(n)||0)+1)}
// Move toward three distinct subpositions without changing the path's hex.
const offsets=Array.from({length:stopLimit},(_,i)=>{
 const a=pi/4+i*TAU/stopLimit;
 return P(5.1*cos(a),5.1*sin(a))
});
function spreadStops(cell,team){
 if(cell.wet)return;
 if(team.length===1){
  const u=team[0];
  if(u.path.length||u.response||u.fireStep||u.diversion?.length||u.column&&!u.column.done||u.g.routed||u.blocked)return;
  if(u.restCell!==cell||u.restStation!==u.station){
   u.restCell=cell;u.restStation=u.station;u.restPoint=postPoint(u,cell)
  }
  const p=u.restPoint,d=D(u,p);
  if(d<.02||!clear(u,p)||occupants[1-u.g.s].has(cell))return;
  const f=Math.min(1,u.type.speed*factor(u.k,cell.t)*.2/d);
  u.x=lerp(u.x,p.x,f);u.y=lerp(u.y,p.y,f);
  return
 }
 const enemies=occupants[1-team[0].g.s].get(cell);
 for(let i=0;i<team.length;i++){
  const u=team[i],offset=offsets[i];
  if(u.diversion?.length)continue;
  let x=cell.x+offset.x,y=cell.y+offset.y;
  for(let j=0;j<4;j++){
   const p=P(x,y);
   if(x>=0&&y>=0&&x<=N&&y<=N&&near(p)===cell&&clear(u,p)){
    const d=D(u,p);if(d<.01)break;
    const f=Math.min(1,u.type.speed*factor(u.k,cell.t)*.2/d);
    const next=P(lerp(u.x,x,f),lerp(u.y,y,f));
    if(enemies&&Array.from(enemies).some(v=>D(next,v)<6&&D(next,v)<D(u,v)))break;
    u.x=next.x;u.y=next.y;break
   }
   x=(x+cell.x)*.5;y=(y+cell.y)*.5
  }
 }
}
