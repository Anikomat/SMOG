// A sector belongs to one formation. The first three cover the objective,
// the next two widen the line, and the rest wait behind the firing line.
const frontWidth=5;
function sectorLabel(g){
 if(g.sector==null)return '';
 return ['正面','北翼','南翼','北侧掩护','南侧掩护'][g.sector]||'后方预备'
}
function openSector(g,lane){
 let taken=new Set();
 for(let f of sim.sides[g.s].groups)if(f!==g&&f.lane===lane&&f.sector!=null)taken.add(f.sector);
 let i=0;while(taken.has(i))i++;
 return i
}
function postSector(g,i){
 let b=objectives[g.lane],side=g.s?1:-1;
 let depth=0,offset=0;
 if(i<frontWidth){
  offset=[0,-64,64,-128,128][i];
  depth=[-18,0,0,-16,-16][i]
 }else{
  let rank=i-frontWidth;
  offset=[0,-1,1,-2,2,-3,3][rank%7]*64;
  depth=76+floor(rank/7)*55;
 }
 let p=P(clamp(b.x+side*depth,15,N-15),clamp(b.y+offset,15,N-15));
 // Reserves should not cross the river merely to wait.
 if(i>=frontWidth&&bank(p)!==side)p.x=river(p.y)+side*(waterWidth(p.y)+56);
 g.sector=i;g.marchOrigin=P(g.x,g.y);g.line=[p];
 for(let u of g.units){u.post=null;u.dest=null;u.path=[]}
}
function reinforceFront(s){
 let groups=sim.sides[s].groups.filter(g=>g.sector!=null);
 for(let g of groups)if(g.waiting||!g.units.some(combat))g.sector=null;
 for(let g of sim.sides[s].groups){
  if(g.autoFront&&g.sector==null&&!g.waiting&&g.units.some(combat)&&!g.routed)
   postSector(g,openSector(g,g.lane))
 }
 for(let b of objectives){
  let pool=groups.filter(g=>g.lane===b.id&&g.sector!=null);
  for(let i=0;i<frontWidth;i++){
   if(pool.some(g=>g.sector===i))continue;
   let best=null,cost=Infinity;
   for(let g of pool){
    if(g.sector<frontWidth||g.cut||g.routed||g.contact||groupLocked(g))continue;
    let d=D(g,b)+100-orgPoints(g)/2;
    if(d<cost){best=g;cost=d}
   }
   if(best)postSector(best,i)
  }
  // A formation can still exist on paper while its replacements are far away.
  // Swap in one nearby reserve, leaving engaged formations on their orders.
  if(b.owner===s&&!b.contested)continue;
  let ready=pool.filter(g=>!g.contact&&!g.cut&&!groupLocked(g)&&!g.routed&&sim.t>=(g.reviewAt||0));
  let spare=ready.filter(g=>g.sector>=frontWidth&&g.units.filter(combat).length>=2).sort((a,c)=>D(a,b)-D(c,b))[0];
  if(!spare)continue;
  let replace=ready.filter(g=>g.sector<frontWidth&&(D(g,b)>D(spare,b)+65||g.units.filter(combat).length<2&&D(spare,b)<165)).sort((a,c)=>D(c,b)-D(a,b))[0];
  if(replace){
   let i=replace.sector;postSector(replace,spare.sector);postSector(spare,i);
   replace.reviewAt=spare.reviewAt=sim.t+22
  }
 }
}
// Share nearby hexes near the requested point. Prefer lateral displacement
// and depth on our own side over pushing another rank through the front.
function reservePost(u,p){
 let g=u.g,used=new Map(),dir=g.s?1:-1;
 for(let f of sim.sides[g.s].groups)for(let v of f.units){
  if(v===u||v.k===5)continue;
  let n=v.slot||v.post;
  if(n)claim(used,n)
 }
 let start=dry(p),best=start,score=Infinity;
 let seen=new Set([start]),ring=[start];
 for(let r=0;r<10&&ring.length;r++){
  let next=[];
  for(let n of ring){
   let load=used.get(n)||0;
   if(load<stopLimit){
    let penalty=Math.max(0,(p.x-n.x)*dir)*1.5;
    let value=D(p,n)+load*16+penalty+(n.t===6?8:0);
    if(value<score){score=value;best=n}
   }
   for(let m of n.nb)if(!seen.has(m)){seen.add(m);next.push(m)}
  }
  if(score<hy*(r+1)-R)break;
  ring=next
 }
 u.station={cell:best,point:p};
 return best
}
function formationPost(u){
 if(u.post)return u.post;
 let g=u.g,team=g.units.filter(v=>v.k!==5),i=team.indexOf(u);
 let p=linePoint(g.line,(i+.5)/team.length);
 if(g.line.length===1){
  let across=Math.min(team.length,g.sector!=null?6:8);
  let row=floor(i/across),width=Math.min(across,team.length-row*across);
  let rear=17*row+(u.k===4?86:u.k===2?15:0);
  let dy=(i%across-(width-1)*.5)*18;
  p=P(p.x+(g.s?1:-1)*rear,p.y+dy)
 }
 return u.post=reservePost(u,p)
}
// Movement is free through allies. Only units at rest claim the hex.
function separateStops(side){
 const resting=new Map(),reserved=new Map(),yielding=[];
 for(let g of side.groups)for(let u of g.units){
  if(u.diversion?.length)claim(reserved,u.diversion.at(-1));
  if(D(u,u.prev)>.01){u.held=null;continue}

  let team=resting.get(u.cell);
  if(!team)resting.set(u.cell,team=[]);
  team.push(u)
 }
 for(let [cell,team] of resting){
  if(team.length>stopLimit){
   team.sort((a,b)=>Number(b.held===cell)-Number(a.held===cell));
   yielding.push(...team.splice(stopLimit))
  }
  for(let u of team)u.held=cell;
  spreadStops(cell,team)
 }
 for(let u of yielding){
  const hostile=occupants[1-u.g.s],start=u.cell;
  const prev=new Map([[start,null]]),queue=[start];
  let end=null;
  for(let i=0;i<queue.length&&!end;i++){
   let n=queue[i];
   for(let edge of n.edges){
    let m=edge.to;
    if(prev.has(m)||hostile.has(m)||!isFinite(edge.weights[u.k]))continue;
    if(n===start&&!canSwim(u.k)&&!clear(u,m))continue;
    prev.set(m,n);queue.push(m);
    if(!m.wet&&(resting.get(m)?.length||0)+(reserved.get(m)||0)<stopLimit){end=m;break}
   }
  }
  if(!end)continue;
  claim(reserved,end);
  let path=[];
  for(let n=end;n!==start;n=prev.get(n))path.push(n);
  u.held=null;u.parkedFor=u.dest===start?start:null;
  u.path=u.diversion=path.reverse();march(u)
 }
}
// A friendly directly between muzzle and target masks the shot.
function clearShot(u,t,origin=u){
 let dx=t.x-origin.x,dy=t.y-origin.y,len=dx*dx+dy*dy;
 let map=occupants[u.g.s];
 function masks(n){
  let set=map.get(n);if(!set)return false;
  for(let f of set){
   if(f===u||f.hp<=0)continue;
   let x=f.x-origin.x,y=f.y-origin.y,dot=x*dx+y*dy;
   if(dot>0&&dot<len&&(x*dy-y*dx)**2<len*(f.k?25:13))return true
  }
  return false
 }
 const start=origin===u?u.cell:origin;
 if(masks(start)||start.adj.some(masks))return false;
 const steps=Math.ceil(Math.sqrt(len)/12);
 for(let i=1;i<steps;i++)if(masks(near(P(origin.x+i*dx/steps,origin.y+i*dy/steps))))return false;
 return true
}
function seekFireLane(u,t){
 if(!canEngage(u)||sim.t<(u.seekAfter||0))return;
 u.seekAfter=sim.t+3;
 const range=u.type.range,d=D(u,t);
 let next=null,score=Infinity;
 for(let n of u.cell.nb){
  if(!roomAt(u.g.s,n)||!withinOrder(u,n,u.slot||u.post)||!clear(u,n))continue;
  let delta=D(n,t);
  if(delta>=range||delta<Math.min(range*.48,d-4)||delta<d-11)continue;
  if(!validFire(u,t,n))continue;
  let v=abs(delta-u.type.ideal)+(u.dest?D(n,u.dest)*.2:0);
  if(v<score){score=v;next=n}
 }
 if(next){u.fireMark=t;u.fireStep=next;u.fireUntil=sim.t+3}
}
