let columnWidth=3;
const columnName=['','单列','双列','三列'];
const isLine=k=>k==='advance'||k==='flank';
const liveRole=(g,k)=>g.units.filter(u=>u.role===k&&!u.spawn);
function record(gs,kind){takeCommand();
 orders.push(gs.map(g=>({g,kind,sector:g.sector,autoFront:g.autoFront,lane:g.lane,task:g.task,line:g.line,plan:g.plan?{advance:g.plan.advance,flank:g.plan.flank,width:g.plan.width,progress:g.plan.flank?new Map(g.units.map(u=>[u,{step:u.column?.step||0,done:!!u.column?.done}])):null}:null})));
 if(orders.length>32)orders.shift()
}
function undoOrder(){
 const o=orders.at(-1);
 if(o?.some(v=>v.g.routed))return orgLockMessage();
 if(!o)return toast('没有可撤销的命令');
 if(o.some(v=>groupLocked(v.g)&&!isLine(v.kind)))return toast('交战期间只能撤销画线指令');
 takeCommand();orders.pop();
 for(let r of o){
 if(r.plan)setPlan(r.g,r.plan);
 else if(isLine(r.kind)){clearPlan(r.g);r.g.task=r.task;r.g.line=r.line;r.g.lane=nearestLane(r.line[0]||r.g)}
 else command(r.g,r.task,r.line);
 if(r.autoFront){
  r.g.autoFront=true;r.g.lane=r.lane;
  postSector(r.g,allied().some(g=>g!==r.g&&g.lane===r.lane&&g.sector===r.sector)?openSector(r.g,r.lane):r.sector)
 }
 }
 toast('已撤销上一道命令');selectTool('move');dirty=true;hud()
}
// One group, one active order. Advance is a destination, flank is a directed route.
function clearPlan(g){
 g.marchOrigin=null;g.aiOrder=null;g.plan=null;g.autoFront=false;g.sector=null;
 for(const u of g.units){
  u.station=null;u.steer=null;u.role='';u.slot=null;u.post=null;u.fireStep=null;u.fireMark=null;u.diversion=null;u.parkedFor=null;u.path=[];u.dest=null;u.evasion=null;u.response=null;u.incoming=null;u.blocked=false;u.column=null
 }
}
const polyLength=arr=>arr.slice(1).reduce((s,v,i)=>s+D(v,arr[i]),0);
function bank(p){return p.x<river(p.y)?-1:1}
function setPlan(g,lines){
 if(g.routed||g.destroyed)return;
 const mode=lines.flank?'flank':'advance';
 if(!lines[mode]){clearPlan(g);g.task='idle';g.line=[];return}
 lineOrder(g,mode,lines[mode],lines.width);
 if(lines.progress)for(let u of g.units)if(lines.progress.has(u)&&u.column)Object.assign(u.column,lines.progress.get(u))
}
function lineOrder(g,mode,line,width=columnWidth){
 if(g.routed||g.destroyed||!line.length)return;
 const pts=line.map(v=>P(v.x,v.y));
 if(mode==='flank'&&polyLength(pts)<3)return;
 if(mode==='advance'&&(pts[0].x>pts.at(-1).x||pts[0].x===pts.at(-1).x&&pts[0].y>pts.at(-1).y))pts.reverse();
 clearPlan(g);g.waiting=false;g.task=mode;g.line=pts;g.lane=nearestLane(pts.at(-1));
 g.plan={[mode]:pts,width,origin:P(g.x,g.y)};
 if(mode==='flank'){
  const n=Math.max(1,Math.ceil(polyLength(pts)/16));
  g.plan.steps=Array.from({length:n+1},(_,i)=>{
   const a=linePoint(pts,i/n),b=linePoint(pts,Math.max(0,(i-1)/n)),c=linePoint(pts,Math.min(1,(i+1)/n));
   const len=D(b,c)||1;
   return {...a,dx:(c.x-b.x)/len,dy:(c.y-b.y)/len}
  })
 }
 assignRoles(g,true)
}
function dropLine(){
 const g=focus();if(!g.plan)return;
 record([g],g.task);clearPlan(g);g.task='idle';g.line=[];hud();dirty=true
}
function assignRoles(g,force=false){
 const p=g.plan;if(!p)return;
 if(!force&&p.size===g.units.length&&g.units.every(u=>u.role===g.task))return;
 p.size=g.units.length;
 if(p.flank){
  // Keep survivors on their current leg. New arrivals join the tail.
  const order=[3,2,1,0,4,5];
  const team=g.units.slice().sort((a,b)=>order.indexOf(a.k)-order.indexOf(b.k)||a.id-b.id);
  let tail=Math.min(p.steps.length,...team.filter(u=>u.column).map(u=>u.column.step));
  if(!team.some(u=>u.column))tail=0;
  const end=p.steps.at(-1);
  team.forEach((u,i)=>{
   u.role='flank';
   let col=u.column||(u.column={step:tail,done:false});
   col.row=floor(i/p.width);col.side=p.width===1?0:p.width===2?(i%2?.72:-.72):[0,-1,1][i%3];col.leg=-1;
   if(u.spawn)col.joining=true;
   const behind=14*(floor(i/6)-floor(team.length/12)),offset=[0,-1,1,-2,2,0][i%6]*14;
   u.slot=dry(P(end.x-end.dx*behind-end.dy*offset,end.y-end.dy*behind+end.dx*offset));
  });
  p.rows=Math.ceil(team.length/p.width);
  return
 }
 const a=g.line[0],b=g.line.at(-1),dx=b.x-a.x,dy=b.y-a.y;
 const team=g.units.filter(combat).sort((u,v)=>(u.x-v.x)*dx+(u.y-v.y)*(dy||.0001));
 for(let u of g.units){u.slot=null;u.post=null;u.role='advance'}
 team.forEach((u,i)=>{
  const at={...linePoint(g.line,(i+.5)/team.length)};
  if(g.line.length===1)at.y+=14*(i-(team.length-1)/2);
  u.slot=reservePost(u,at);u.dest=null;u.path=[]
 });
 const guns=g.units.filter(u=>u.k===4);
 guns.forEach((u,i)=>{
  const pt=linePoint(g.line,(i+.5)/guns.length),d=D(pt,p.origin)||1;
  const back=Math.min(110,d*.7)/d;
  u.slot=reservePost(u,P(pt.x+(p.origin.x-pt.x)*back,pt.y+(p.origin.y-pt.y)*back));u.dest=null;u.path=[]
 })
}
function prepareColumn(g){
 const p=g.plan;
 p.pace=Infinity;p.tail=p.steps.length;p.head=0;p.jam=0;p.obstacle=null;
 for(const u of g.units){
  const col=u.column;
  if(!col.done&&!col.joining)p.pace=Math.min(p.pace,col.step+col.row);
  p.head=Math.max(p.head,col.step);p.tail=Math.min(p.tail,col.step);
  if(u.blocked){p.jam++;p.obstacle??=p.steps[col.step]||u.slot}
 }
}
function columnMove(u){
 const g=u.g,p=g.plan,col=u.column,n=p.steps.length;
 u.blocked=false;
 if(col.done)return;
 if(!col.joining&&col.step<n&&col.step+col.row>p.pace+1&&(col.step||D(u,p.steps[0])<36))return;
 // Each station has one to three lateral positions. Narrow banks collapse to the centre.
 if(col.leg!==col.step||!u.dest){
  const at=p.steps[col.step];
  let dest=u.slot;col.waypoint=null;
  if(at){
   const target=P(at.x-at.dy*col.side*12,at.y+at.dx*col.side*12);
   dest=canSwim(u.k)?near(target):dry(target);
   if(D(dest,at)>20||dest.wet&&!near(at).wet)dest=canSwim(u.k)?near(at):dry(at);
   if(near(target)===dest&&target.x>=0&&target.y>=0&&target.x<=N&&target.y<=N&&
      (canSwim(u.k)||clear(dest,target)))col.waypoint=target;
   if(D(dest,at)>22){u.blocked=true;return}
  }
  if(sim.t<(col.retry||0)){u.blocked=true;return}
  let path;
  if(dest===u.cell)path=[dest];
  else if(u.cell.edges.some(e=>e.to===dest&&isFinite(e.weights[u.k]))&&(canSwim(u.k)||clear(u,dest)))path=[dest];
  else path=col.step===0?plannedRoute(u,dest):route(u,dest);
  if(at&&col.step>0&&!col.joining&&(!path.length||path.some(q=>D(q,at)>44))){
   const alt=[near(at),...near(at).adj].filter(q=>D(q,at)<21&&(!q.wet||canSwim(u.k))&&!occupants[1-g.s].has(q)&&(canSwim(u.k)||clear(u,q))&&D(u,q)<27);
   alt.sort((a,b)=>D(a,at)-D(b,at));
   if(alt.length){dest=alt[0];col.waypoint=null;path=[dest]}
  }
  if(!path.length||!col.joining&&col.step>0&&at&&path.some(q=>D(q,at)>44)){
   col.retry=sim.t+2;u.blocked=true;return
  }
  u.path=path;u.dest=dest;col.leg=col.step
 }
 const atStation=()=>col.step===n?u.cell===u.dest:D(u,col.waypoint||u.dest)<=3||(!u.path.length&&u.cell===u.dest);
 if(!atStation()&&u.path.length)march(u);
 if(!u.dest){u.blocked=true;col.retry=sim.t+1;return}
 if(atStation()){
  col.joining=false;if(col.step<n)col.step++;else col.done=true;
  u.dest=null;u.path=[];u.spawn=false;col.leg=-1
 }else if(u.blocked||!u.path.length){u.dest=null;u.path=[];col.retry=sim.t+.6;u.blocked=true}
}
function plannedRoute(u,dest){
 const g=u.g;
 if(!combat(u)||!g.line.length||!['advance','flank'].includes(g.task)||D(u,dest)<68)return route(u,dest);
 const start=near(u),end=dest.wet&&canSwim(u.k)?dest:dry(dest),len=D(start,end);
 if(len<62)return route(u,dest);
 const dx=(end.x-start.x)/len,dy=(end.y-start.y)/len;
 const origin=g.marchOrigin||g.plan?.origin||g;
 const column=g.plan?.flank;
 const focus=column?g.line[0]:linePoint(g.line,.5);
 const projectSide=p=>dx*p.y-dy*p.x;
 const from=projectSide(start)-projectSide(origin);
 const to=projectSide(end)-projectSide(focus);
 // Place each file on the same side as its assigned final position.
 const offset=column?(u.column?.side||0)*17:clamp(to*1.28,-68,68);
 const bend=round(clamp(offset-(from+to)*.5,-60,60)/4)*4;
 return route(u,end,u.k,{dx,dy,len,bend,key:bend})
}
function planSummary(g){
 const p=g.plan;if(!p)return '';
 if(p.flank){
  if(!g.units.length)return '等待集结';
  if(g.units.every(u=>u.column?.done))return '出口警戒';
  if(p.jam)return '受阻 '+p.jam;
  return '穿插 '+floor(100*(p.tail||0)/p.steps.length)+'%'
 }
 const team=g.units.filter(combat);
 return '展开 '+team.filter(u=>u.slot&&D(u,u.slot)<16).length+'/'+team.length
}
function planStatus(){
 const g=focus(),p=g.plan,box=$('pairPanel');
 let info=p?.flank?columnName[p.width]+'纵队 · 先头 '+(p.head||0)+' / '+p.steps.length+' · 队尾 '+(p.tail||0):'前沿展开 · 到线驻守';
 let key=[g.id,g.task,!!p,info,planSummary(g)].join();
 if(box.dataset.state===key)return;box.dataset.state=key;
 box.replaceChildren();if(!p)return;
 box.innerHTML='<div class="row"><b>'+planSummary(g)+'</b><button class="taskChip">取消命令 ×</button></div><small>'+info+'</small>';
 box.querySelector('button').onclick=dropLine
}
function drawPlan(g,strong){
 const p=g.plan,pts=g.line.map(loc),end=pts.at(-1);
 c.save();c.globalAlpha=strong?1:.55;strokeLine(pts,g.task);
 if(p.flank){
  let q=pts[0];disk(c,q.x,q.y,5,dark);disk(c,q.x,q.y,3,gold);
  let a=pts.at(-2);c.save();c.translate(end.x,end.y);c.rotate(Math.atan2(end.y-a.y,end.x-a.x));
  poly(c,[[7,0],[-12,-8],[-9,0],[-12,8]],dark);poly(c,[[4,0],[-9,-5],[-6,0],[-9,5]],gold);c.restore();
  if(strong&&p.obstacle){let m=loc(p.obstacle);box(m.x-27,m.y-11,54,21,0,'#351911','#ff8958');label('× 受阻',m.x,m.y,'#ffb079',12)}
  if(strong&&p.tail>0){let dot=loc(p.steps[p.tail-1]);disk(c,dot.x,dot.y,5,dark);disk(c,dot.x,dot.y,3,'#fff2a0')}
 }else if(strong){
  for(let u of g.units)if(u.slot&&combat(u)){let pt=loc(u.slot);disk(c,pt.x,pt.y,3,dark);disk(c,pt.x,pt.y,2,'#8eeaff')}
 }
 c.restore()
}
function drawTags(){
 for(let g of chosen())if(g.plan){
 let t=loc(g.line.at(-1)),x=t.x,y=t.y-22,clr=g.task==='flank'?gold:'#8adeff';
 if(hit.some(f=>abs(f.v.x-x)<62&&abs(f.v.y-y)<33))y-=30;
 box(x-43,y-10,86,20,0,'#071823ee',clr);label(pad(g.id+1)+' '+planSummary(g),x,y,clr,12)
 }}

