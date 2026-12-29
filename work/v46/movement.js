// Hexes own capacity and topology. A post keeps its continuous formation target.
function postPoint(u,n){
 const key=(u.id*1381+u.g.id*733+u.g.s*10301)&65535;
 const a=noiseData[key]*TAU,r=2.4+noiseData[(key+9)&65535]*2;
 const raw=u.station?.cell===n?u.station.point:null;
 let x=r*cos(a),y=r*sin(a);
 if(raw){
  const f=Math.min(.85,5/(D(raw,n)||1));
  x=x*.44+(raw.x-n.x)*f;y=y*.44+(raw.y-n.y)*f
 }
 const d=Math.hypot(x,y);
 if(d<1.6){x=1.8*cos(a);y=1.8*sin(a)}
 for(let j=0;j<5;j++){
  const q=P(n.x+x,n.y+y);
  if(q.x>=0&&q.y>=0&&q.x<=N&&q.y<=N&&near(q)===n&&inRiver(q.x,q.y)===n.wet&&
   (n.wet||clear(n,q)))return q;
  x*=.5;y*=.5
 }
 return n
}
// Pull the path taut inside its original corridor. Keep turns around water,
// narrow crossings and opposing units. Never modify the shared A* cache.
function steerPoint(u,hostile){
 const path=u.path;
 if(u.steer?.path===path&&u.steer.node===path[0])return u.steer.point;
 const last=path.length-1;
 const special=u.fireStep||u.response?.kind==='evade'||u.g.routed;
 const limit=special?0:Math.min(last,9);
 for(let i=limit;i>=0;i--){
  const n=path[i];
  let p=n;
  if(!special&&!n.wet){
   p=i===last&&u.column?.waypoint&&u.dest===n?u.column.waypoint:postPoint(u,n);
   if(i<last&&!canSwim(u.k)&&!clear(p,path[i+1]))p=n
  }
  if(!i&&p!==n&&!canSwim(u.k)&&!clear(u,p))p=n;
  if(i){
   const x=p.x-u.x,y=p.y-u.y,len=Math.hypot(x,y);
   if(len<1)continue;
   let ok=true,water=false;
   for(let j=0;j<=i;j++){
    const m=path[j],dx=m.x-u.x,dy=m.y-u.y;
    if(m.wet)water=true;
    if(abs(dx*y-dy*x)>len*10||dx*x+dy*y< -len*8){ok=false;break}
   }
   if(!ok)continue;
   for(let t=3;t<len;t+=4){
    const q=near(P(u.x+x*t/len,u.y+y*t/len));
    if(hostile.has(q)||q.wet&&!water){ok=false;break}
   }
   if(!ok||(!water||!canSwim(u.k))&&!clear(u,p))continue;
   path.splice(0,i)
  }
  u.steer={path,node:n,point:p};
  return p
 }
}
