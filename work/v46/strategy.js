// Separate commander rolls from the combat random stream.
function drawFormation(side,armor){
 const roll=side.roll??=rng(Math.floor(Math.random()*4294967296));
 const recent=side.recent??=[];
 let total=0,idx;
 const pool=[];
 for(const [i,f] of formations.entries()){
  if(costOf(f.kinds)>side.money)continue;
  let weight=[1,1.3,1,armor?3:1,1.2,1.4,1.1,1,.55][i]??1;
  if(recent.includes(i))weight*=.18;
  total+=weight;pool.push([i,total])
 }
 let r=roll()*total;
 idx=pool.find(pair=>pair[1]>r)?.[0];
 if(idx!==undefined){recent.unshift(idx);recent.length=Math.min(2,recent.length)}
 return idx
}
// Use our connected land boundary, including exposed salients away from A/B/C.
function survey(s){
 const side=sim.sides[s],dir=s?-1:1;
 if(side.survey?.tick===sim.ticks)return side.survey;
 const preference=side.wingBias??=((side.roll??=rng(Math.floor(Math.random()*4294967296)))()<.5?-1:1);
 const friendly=[],seen=[],bands=new Map();
 for(let g of side.groups)if(!g.routed)for(let u of g.units)if(combat(u)&&!u.spawn)friendly.push(u);
 for(let g of sim.sides[1-s].groups)for(let u of g.units)if(u.spotted&&combat(u))seen.push(u);
 for(let n of hex){
  if(n.link!==s||n.y<48||n.y>N-48||!n.nb.some(m=>m.link!==s))continue;
  const key=floor(n.y/76),depth=dir*(river(n.y)-n.x);
  const b=objectives[nearestLane(n)],off=D(n,b);
  if(off<85&&depth<58)continue;
  const score=depth-Math.abs(n.y-76*key-38)*.3;
  if(!bands.has(key)||bands.get(key).score<score)bands.set(key,{n,score,depth,b,off})
 }
 const gaps=[...bands.values()];
 for(let a of gaps){
  let near=0,hostile=0;
  for(let u of friendly)if(D(u,a.n)<86)near++;
  for(let u of seen)if(D(u,a.n)<105)hostile++;
  a.urgent=a.depth>70&&near<6||hostile>near+2;
  a.fill=Math.min(240,a.depth)*.8+Math.min(8,hostile)*13-near*16-Math.abs(a.off-145)*.35;
  a.wing=85+(Math.sign(a.n.y-N/2)===preference?78:0)-Math.abs(a.off-160)*.48-hostile*35-near*6-Math.max(0,a.depth-35);
 }
 return side.survey={tick:sim.ticks,gaps,seen}
}
// Find a dry corridor across the seam, bending toward the adjacent lane's rear.
function corridor(s,a,seen){
 const dir=s?-1:1,start=a.n;
 const goal=P(start.x+dir*126,start.y+Math.sign(a.b.y-start.y)*75);
 const queue=[start],prev=new Map([[start,null]]);
 let end=start,best=D(start,goal);
 for(let i=0;i<queue.length;i++){
  const n=queue[i];
  for(let m of n.nb){
   if(prev.has(m)||D(start,m)>177||dir*(m.x-start.x)<-10||D(m,a.b)<70)continue;
   if(seen.some(u=>D(m,u)<47))continue;
   prev.set(m,n);queue.push(m);
   const d=D(m,goal);
   if(d<best&&m.link!==s){best=d;end=m}
  }
 }
 if(dir*(end.x-start.x)<80)return null;
 let path=[];
 for(let n=end;n;n=prev.get(n))path.push(n);
 return path.reverse()
}
function blockLine(s,n){
 const ends=[-1,1].map(sign=>{
  let p=n;
  for(let i=0;i<3;i++){
   let next=p.nb.filter(q=>sign*(q.y-p.y)>8&&q.link===s)
    .sort((a,b)=>abs(a.x-n.x)-abs(b.x-n.x))[0];
   if(!next)break;
   p=next
  }
  return p
 });
 return D(...ends)>25?ends:null
}
function issueSector(g,kind,n,line,hub=null){
 lineOrder(g,kind==='wing'?'flank':'advance',line,2);
 g.aiOrder={kind,n,hub,since:sim.t,last:sim.t,progress:-Infinity};
 if(!g.s&&hub!=null)report('AI · '+g.name+' 穿插至 '+keys[hub]);
 else if(!g.s)report('AI · '+g.name+' '+keys[nearestLane(n)]+' 线'+(kind==='wing'?'侧翼穿插':kind==='hold'?'出口展开':'补防缺口'))
}
function sendSector(g,urgentOnly=false){
 const s=g.s,gs=sim.sides[s].groups;
 if(g.plan||g.contact||groupLocked(g)||g.org<45||g.units.filter(combat).length<4)return false;
 if(defendHub(g))return true;
 const jobs=gs.filter(f=>f.aiOrder);
 const main=gs.filter(f=>f.autoFront&&!f.routed&&!f.destroyed&&f!==g);
 const {gaps,seen}=survey(s);
 const mobile=g.units.filter(u=>u.k>=1&&u.k<=3).length>=6;
 const options=[];
 for(let a of gaps){
  if(jobs.some(f=>D(f.aiOrder.n,a.n)<112))continue;
  const travel=D(g,a.n)*.16;
  if(a.urgent||!urgentOnly&&jobs.length<main.length&&a.fill>-58)
   options.push({a,wing:false,value:a.fill-travel+(a.urgent?400:0)});
  if(!urgentOnly&&mobile&&a.wing>0&&jobs.length<main.length&&jobs.filter(f=>f.aiOrder.kind==='wing').length<Math.ceil(main.length/3))
   options.push({a,wing:true,value:a.wing-travel})
 }
 if(biome===3&&!urgentOnly&&mobile&&!options.some(o=>o.a.urgent)&&raidHub(g,options,jobs,seen))return true;
 for(let {a,wing} of options.sort((a,b)=>b.value-a.value)){
  let n=a.n;
  if(!wing)for(let i=0;i<2;i++)n=n.nb.find(m=>m.link===s&&(m.x-n.x)*(s?1:-1)>13)||n;
  const line=wing?corridor(s,a,seen):blockLine(s,n);
  if(!line)continue;
  issueSector(g,wing?'wing':'fill',a.n,line);
  return true
 }
 return false
}
function reviewSectors(s){
 hubResponse(s);
 const gs=sim.sides[s].groups;
 for(let g of gs){
  const job=g.aiOrder;
  if(!job||!g.plan||g.routed||g.destroyed||g.waiting||!g.units.length)continue;
  const p=g.plan,age=sim.t-job.since;
  // Do not wait at the exit indefinitely for replacements travelling from base.
  if(p.flank&&p.head>=p.steps.length&&D(g,p.flank.at(-1))<55&&
     g.units.filter(u=>u.column?.done||D(u,p.flank.at(-1))<52).length>=g.units.length*.7){
   if(job.hub!=null){
    const b=objectives[job.hub];
    if(command(g,'advance',[b])!==false)continue
   }
   const exit=dry(p.flank.at(-1)),line=blockLine(s,exit);
   if(line){issueSector(g,'hold',exit,line);continue}
  }
  const progress=p.flank?(p.head||0)*18+(p.tail||0)*25-D(g,p.flank.at(-1)):-D(g,job.n);
  if(progress>job.progress+5){job.progress=progress;job.last=sim.t}
  if(g.contact||groupLocked(g))continue;
  if(!g.cut&&sim.t-job.last<36&&(p.flank||age<80||D(g,job.n)>90))continue;
  if(!g.cut&&!p.flank&&survey(s).gaps.some(a=>a.urgent&&D(a.n,job.n)<105))continue;
  command(g,'advance',[objectives[chooseFront(s)]])
 }
 // Redirect one spare unengaged group when a new breach appears.
 const spare=gs.filter(g=>g.autoFront&&!g.cut&&!g.contact&&!g.routed&&!g.waiting&&!g.destroyed&&
  gs.some(f=>f!==g&&f.autoFront&&!f.routed&&!f.destroyed&&f.lane===g.lane&&f.units.some(combat)));
 if(spare.length){
  const breach=survey(s).gaps.find(a=>a.urgent&&!gs.some(g=>g.aiOrder&&D(g.aiOrder.n,a.n)<112));
  if(breach)for(let g of spare.sort((a,b)=>D(a,breach.n)-D(b,breach.n)))if(sendSector(g,true))break
 }
}
