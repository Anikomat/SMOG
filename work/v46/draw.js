const cv=$('world'),screen=cv.getContext('2d',{alpha:false}),blue='#1876ae',red='#c02924',gold='#ffbd59',dark='#0b121a';let c=screen;
let parts=[];
let w,h,dpr,sx,sy,ox,oy,hit=[],drag=null,labels=[];
function resize(){
 w=cv.clientWidth;h=cv.clientHeight;dpr=Math.min(1,window.devicePixelRatio||1);cv.width=round(w*dpr);cv.height=round(h*dpr);dirty=true
}
$('plus').onclick=()=>zoomBy(1.3);$('minus').onclick=()=>zoomBy(1/1.3);$('fit').onclick=fit;
for(let k in show)$(k).onclick=()=>{if(k==='clean')leaveBattle(false);show[k]=!show[k];$(k).classList.toggle('on',show[k]);if(k==='clean'){$('map').classList.toggle('clean',show.clean);$('hint').hidden=true;drag=null};dirty=true};
function label(txt,x,y,color,size=13,glow=false,font='Microsoft YaHei'){
 c.font=(font==='Consolas'?size:12)+'px Field12, SimHei, monospace';c.textAlign='center';c.textBaseline='middle';
 if(glow){c.lineWidth=3;c.strokeStyle='#f8e8c2a8';c.strokeText(txt,x,y)}
 c.fillStyle=color;c.fillText(txt,x,y)
}
function box(x,y,w,h,r,fill,border,width=1){c.beginPath();c.rect(round(x),round(y),round(w),round(h));c.fillStyle=fill;c.fill();if(border){c.strokeStyle=border;c.lineWidth=width;c.stroke()}}
function arrow(points,col,strong){
 if(points.length<2)return;
 path(c,points,'#192e3970',strong?6:4);path(c,points,col,strong?3:2,[9,5]);
 let a=points.at(-1),b=points.at(-2),ang=Math.atan2(a.y-b.y,a.x-b.x);
 c.save();c.translate(a.x,a.y);c.rotate(ang);poly(c,[[4,0],[-11,-7],[-7,0],[-11,7]],col);c.restore()
}
function strokeLine(pts,mode){
 if(!pts.length)return;
 const along=mode==='flank',color=along?gold:'#85efff',marks=new Path2D();
 let prev=pts[0],walk=0;
 for(let q of pts){
 let dx=q.x-prev.x,dy=q.y-prev.y,L=Math.hypot(dx,dy),n=Math.ceil(L/2)||1;
 for(let i=1;i<=n;i++){
 let x=2*round((prev.x+dx*i/n)/2),y=2*round((prev.y+dy*i/n)/2);
 marks.rect(x,y,3,3);walk+=L/n;
 if(walk>42){walk=0;for(let j=1;j<=4;j++)for(let sign of [-1,1]){
 marks.rect(x+round((-dx*(along?2:0)-sign*dy)*j/L),y+round((-dy*(along?2:0)+sign*dx)*j/L),3,3)
 }}
 }prev=q}
 c.strokeStyle='#0a1721';c.lineWidth=2;c.stroke(marks);c.fillStyle=color;c.fill(marks);
 for(let p of [pts[0],pts.at(-1)])box(p.x-3,p.y-3,7,7,0,color,dark);
}
// Show one actual route per travel mode, without averaging across the water.
function showApproach(g){
 let groups=new Map();
 for(let u of g.units){
 if(!combat(u)||u.spawn)continue;
 let dest=u.dest||targetFor(u);if(!dest)continue;
 let r=u.dest?u.path:plannedRoute(u,dest);
 let wet=inRiver(u.x,u.y)||r.some(n=>n.wet),bridge=r.some(n=>n.t===6);
 if(!r.length)continue;
 if(!wet&&!bridge&&D(u,dest)<65&&bank(u)===bank(dest))continue;
 let type=wet?'泅渡':bridge?'过桥':'陆路';
 if(!groups.has(type))groups.set(type,[]);
 groups.get(type).push({u,r})
 }
 if(!groups.size)return false;
 let split=groups.size>1;
 for(let [k,list] of groups){
 let {u,r}=list.reduce((a,b)=>a.r.length>=b.r.length?a:b);
 let color=k==='泅渡'?'#72f6ff':split?gold:'#a0daff';
 let pts=[loc(u),...r.map(loc)];
 if(pts.length>1){
 arrow(pts,color,true);
 if(split&&r.length>6&&zoom>1.2){
 let t=pts[round((pts.length-1)*(k==='泅渡'?.39:.48))];
 if(D(t,pts[0])>52&&D(t,pts.at(-1))>40){
 let dy=k==='泅渡'?19:-18;
 box(t.x-24,t.y+dy-10,48,20,4,'#14252bea',color);label(k+' '+list.length,t.x,t.y+dy,color,12)
 }}
 }
 if(split||D(loc(g),pts[0])>35)for(let item of list){
 let v=loc(item.u);disk(c,v.x,v.y,5,'#152932');disk(c,v.x,v.y,3.2,color);
 parts.push({v,u:item.u,g})
 }
 }
 return true
}
function ordersMap(){
 for(let g of allied()){
 let strong=sel.includes(g.id);if(g.plan){drawPlan(g,strong);continue}if(!g.line.length||!g.units.length)continue;
 if(!strong&&g.autoFront)continue;
 if(strong&&g.autoFront&&sx>=1.1)for(let u of g.units)if(u.post&&combat(u)){
  let v=loc(u.post);disk(c,v.x,v.y,4,dark);disk(c,v.x,v.y,2.3,'#91e3ff')
 }
 let dest=linePoint(g.line,.5),p=loc(visualAnchor(g)),q=loc(dest);
 if(g.line.length>1)strokeLine(g.line.map(loc),g.task);
 if(strong&&g.task==='advance'&&g.line.length===1&&showApproach(g))continue;
 if(D(p,q)<43)continue;
 if(strong&&zoom>=1.5){
 let u=g.units.find(v=>v.path.length>0&&v.k!==5);if(u)path(c,[loc(u),...u.path.map(loc)],'#fef0c5',2,[4,5]);else if(sim.paused&&g.units.length){let a=g.units[0];path(c,[loc(a),...plannedRoute(a,dest).map(loc)],'#fef0c5',2,[4,5])}
 }
 let v=P(lerp(p.x,q.x,1-20/D(p,q)),lerp(p.y,q.y,1-20/D(p,q)));
 arrow([p,v],g.task==='advance'?(strong?'#76d2ff':'#d8f1ffcd'):gold,strong)
 }
 if(drag&&drag.draw&&drag.mode!=='barrage')strokeLine(drag.line.map(loc),tool)
}
function flags(){
 for(let b of objectives){
 let p=loc(b),x=round(p.x),y=round(p.y),clr=b.owner===0?'#65beff':b.owner===1?'#ff8971':'#ffdb80';
 c.save();c.translate(x,y);
 c.save();c.scale(1,ortho?1:.5);disk(c,0,0,sx*56*(ortho?1:Math.SQRT2),clr+'15');c.setLineDash([5,5]);c.strokeStyle='#2e321d8c';c.lineWidth=3;c.stroke();c.strokeStyle=clr;c.lineWidth=1.5;c.stroke();c.restore();
 path(c,[P(0,-8),P(0,-33)],'#262e2c',2);
 for(let j=-9;j<=9;j++){
  let n=b.home!=null?16:19-2*abs(j);
  box(-n-2,j*2-31,2*n+4,2,0,'#10170f');
  box(-n,j*2-31,2*n,2,0,clr);
  if(n>3&&(b.home==null||abs(j)<9))box(3-n,j*2-31,2*n-6,2,0,'#151d17')
 }
 label(keys[b.id],0,-29,clr,24,false,'Consolas');
 if(inSight(b)&&abs(b.cap)>.01&&abs(b.cap)<.99){box(-24,8,48,5,2,dark);box(-23,9,46*abs(b.cap),3,1,b.cap>0?'#53b7fa':'#ff7855')}
 if(inSight(b)&&b.contested){for(let i=-18;i<18;i+=6)box(i,15,6,4,0,i%12?'#ff7551':'#52baff')}
 c.restore()
 }
 for(let s=0;s<2;s++){
 let p=loc(bases[s]);c.save();c.translate(p.x,p.y);
 let color=s?'#f05639':'#319aff';
 box(-8,-3,16,6,0,'#181d1c');box(-5,-3,10,3,0,color);
 box(-2,-30,4,29,0,'#1b2020');box(-1,-29,1,26,0,'#e9e1b6');
 box(0,-29,22,15,0,'#14191b');box(1,-28,20,13,0,color);box(4,-26,14,2,0,'#fffbde');box(4,-21,14,2,0,'#fffbde');c.restore()
 }}
function badge(g,p,ghost,on,scale){
 let col=g.s?red:blue;
 c.save();c.translate(round(p.x),round(p.y));
 if(ghost)c.globalAlpha=.79;
 const extra=g.s?0:6,bw=round(28*scale),bh=round(14*scale),top=-round(16*scale);
 if(on){
  box(-bw-5,top-5,bw*2+10,bh*2+13+extra,0,'#0c1b0b');
  box(-bw-4,top-4,bw*2+8,bh*2+11+extra,0,'#a2fa31')
 }
 box(-bw-2,top-2,bw*2+4,bh*2+7+extra,0,'#0c1317');
 box(-bw-1,top-1,bw*2+2,bh*2+2,0,'#f0f4dc');
 box(-bw,top,bw*2,bh*2,0,col);
 box(-bw,top,bw*2,2,0,'#ffffff40');box(-bw,top+2*bh-2,bw*2,2,0,'#07102054');
 if(ghost)for(let x=-bw;x<bw;x+=5)for(let y of [top-1,top+bh*2])box(x,y,2,1,0,'#141b19');
 c.save();
 const cols=round(26*scale),rows=round(18*scale);
 c.fillStyle='#fff';
 for(let j=0;j<9;j++)for(let i=0;i<13;i++)if(troopBits[g.s?g.reportIcon:g.icon][j]&(1<<(12-i))){
  let x=round(i*cols/13),y=round(j*rows/9);
  c.fillRect(round(-23*scale)+x,round(-11*scale)+y,Math.max(1,round((i+1)*cols/13)-x),Math.max(1,round((j+1)*rows/9)-y))
 }
 c.restore();
 if(!g.s){
  const y=top+2*bh+1;
  c.fillStyle='#29302b';c.fillRect(-bw,y,2*bw,8);
  c.fillStyle='#ffda45';c.fillRect(-bw,y,round(2*bw*frontStrength(g).ratio),3);
  c.fillStyle='#59eb78';c.fillRect(-bw,y+5,round(2*bw*clamp(g.org/100)),3)
 }
 c.scale(scale,scale);
 let number=pad(g.id+1);
 label(number,15,-1,'#fff',Math.min(scale<.58?19:16,38/number.length),false,'Consolas');
 if(ghost){label('·  ·  ·',0,15,'#fdd6aa',10)}

 if(!g.s&&!ghost&&(g.routed||!g.s&&g.org<=orgRule.warn)){
 let txt=g.routed?(g.rally?'重整':'撤退')+' '+orgValue(g)+'%':'组织 '+orgValue(g)+'%';
 box(-33,-42,66,19,4,'#351f1bed',g.routed?'#fa8d6b':'#e9be83');label(txt,0,-32,g.routed?'#ffae91':'#ffdc90',11)
 }else if(!g.s&&(g.cut||g.contact)){
 let txt=g.cut?'断补':g.adv+'%',clr=g.cut||g.adv<40?'#ffb9a1':g.adv>60?'#b4ffcf':gold;
 box(-21,-41,42,19,5,dark);label(txt,0,-31,clr,12)
 }
 c.restore()
}
const badgeMemory=new WeakMap();
function visualAnchor(g){
 let x=0,y=0,n=0,rank=0;
 for(let u of g.units){
  if(u.spawn)continue;
  const priority=u.role==='advance'?3:u.k!==5?2:1;
  if(priority<rank)continue;
  if(priority>rank){x=y=n=0;rank=priority}
  x+=u.x;y+=u.y;n++
 }
 return n?P(x/n,y/n):g
}
function groupMap(bars){
 hit=[];
 const now=performance.now(),close=clamp((sx-.55)/3.6);
 const scale=.75,dx=53,dy=55;
 const offset=clamp((sx-.78)*42,0,28)+close*15;
 const flags=objectives.map(loc),homes=bases.map(loc);
 for(let side of sim.sides)for(let g of side.groups){
  let ghost=g.s&&!g.visible;if(!g.units.length&&!ghost||ghost&&sim.t-g.seen>65)continue;
  let on=!g.s&&sel.includes(g.id),centerPos=g.s?g.last:visualAnchor(g);
  const dest=project(centerPos);
  let state=badgeMemory.get(g);
  if(!state||ghost!==state.ghost||ortho!==state.ortho||now-state.time>700||D(state,dest)>170){
   state={x:dest.x,y:dest.y,ghost,ortho,time:now,slot:0};badgeMemory.set(g,state)
  }
  // Smooth the centre in map coordinates, so camera pans are immediate.
  let dt=clamp((now-state.time)/1000,0,.15),ease=sim.paused?1:1-exp(-dt*8);
  state.time=now;
  state.x+=ease*(dest.x-state.x);state.y+=ease*(dest.y-state.y);
  let p=scr(state);
  if(!ghost&&sx>1.48&&!g.s)for(let u of g.units){
   let v=loc(displayPosition(u));
   if(v.x< -20||v.y< -20||v.x>w+20||v.y>h+20)continue;
   parts.push({v,g,u});if(on&&u.k===5)path(c,[p,v],'#f6e4ab90',1.4,[4,4]);
  }
  if(p.x< -112||p.x>w+112||p.y< -100||p.y>h+155)continue;
  // Retain the previous displacement. Health bars and transient combat
  // indicators never move a counter. Resolve only stable label collisions.
  function place(k){
   if(!k)return P(0,-offset);
   let ring=1+floor((k-1)/8),angle=(k-1)*pi/4+(g.s?0:pi);
   return P(round(cos(angle))*ring*dx,round(sin(angle))*ring*dy-offset)
  }
  function free(delta,pad){
   let x=p.x+delta.x,y=p.y+delta.y;
   return !flags.some(b=>abs(x-b.x)<34+dx*.5+pad&&y>b.y-56-dy*.4-pad&&y<b.y+22+pad)&&
    !homes.some(b=>abs(x-b.x)<28+dx*.5+pad&&abs(y-b.y)<14+dy*.5+pad)&&
    !hit.some(t=>abs(t.goal.x-x)<dx-1+pad&&abs(t.goal.y-y)<dy-1+pad)
  }
  let target=place(state.slot);
  if(state.slot&&free(place(0),7)){state.slot=0;target=place(0)}
  else if(!free(target,-3)){
   for(let k=0;k<=32;k++){let v=place(k);if(free(v,0)){state.slot=k;target=v;break}}
  }
  if(!state.delta||sim.paused)state.delta=target;
  let delta=state.delta;
  delta.x+=ease*(target.x-delta.x);delta.y+=ease*(target.y-delta.y);
  let v=P(p.x+delta.x,p.y+delta.y);
  if(D(p,v)>18){path(c,[p,v],'#15222b90',2);path(c,[p,v],g.s?'#ffa996b0':'#c3eaffb0',1);disk(c,p.x,p.y,2,g.s?red:blue)}
  hit.push({g,ghost,on,p,v,scale,goal:P(p.x+target.x,p.y+target.y)})
 }
 for(let f of hit){
  badge(f.g,f.v,f.ghost,f.on,scale);
  if(!f.g.s&&f.g.units.some(u=>inRiver(u.x,u.y))){
   let y=f.v.y+24;box(f.v.x-16,y,32,14,4,'#0b4259');label('泅渡',f.v.x,y+7,'#bceaff',10)
  }
 }
}
function draw(){
 view();c.setTransform(dpr,0,0,dpr,0,0);c.lineCap=c.lineJoin='round';parts=[];drawLandscape();if(show.clean)hit=[];else{if(!battleView)ordersMap();let bars=actionLayer();if(battleView)hit=[];else{flags();drawEntries();groupMap(bars);drawTags();drawBarrage()}}if(drag?.box)paintSelection();let rk=[sim.ticks,ox,oy,sx,ortho,w,h,sel,seed,biome].join(':');if(rk!==radarKey){overview();radarKey=rk}let factor=zoom.toFixed(1)+'×';if($('factor').textContent!==factor)$('factor').textContent=factor;dirty=false
}
const pointer=e=>{let a=cv.getBoundingClientRect();return P(e.clientX-a.left,e.clientY-a.top)},atHit=p=>hit.find(f=>abs(f.v.x-p.x)<29*f.scale+4&&p.y>f.v.y-17&&p.y<f.v.y+(f.g.s?16:22))||(!show.clean&&parts.find(f=>D(p,f.v)<11));
function objectiveAt(p){return objectives.find(b=>{let q=loc(b);return Math.abs(q.x-p.x)<34&&p.y-q.y>=-69&&p.y-q.y<=11})}
function commandPoint(p){return objectiveAt(p)||world(p)}
function boxTargets(d){
 const inside=v=>v.x>=Math.min(d.p.x,d.end.x)&&v.x<=Math.max(d.p.x,d.end.x)&&v.y>=Math.min(d.p.y,d.end.y)&&v.y<=Math.max(d.p.y,d.end.y);
 return [...new Set(hit.concat(parts).filter(f=>!f.g.s&&inside(f.v)).map(f=>f.g.id))]
}
function paintSelection(){
 let {p,end}=drag;
 if(D(p,end)<5)return;
 c.save();c.fillStyle='#8bdbff36';c.strokeStyle='#efffff';c.lineWidth=1.6;c.shadowColor='#142d43';c.shadowBlur=0;
 c.fillRect(p.x,p.y,end.x-p.x,end.y-p.y);c.strokeRect(p.x,p.y,end.x-p.x,end.y-p.y);
 let n=boxTargets(drag).length,x=clamp(end.x+36,34,w-34),y=clamp(end.y-16,14,h-14);
 box(x-30,y-12,60,24,4,'#13252ee8','#b5e7ff');label(n+' 个群',x,y,'#e7f6ff',12);c.restore()
}
function selectArea(d,e){
 const items=boxTargets(d);if(!items.length)return;
 const add=d.shift||e.shiftKey;
 sel=[...new Set(add?sel.concat(items):items)];
 switchTab(false);hud();dirty=true
}
function stopDrag(){
 const d=drag;drag=null;
 if(d&&cv.hasPointerCapture(d.id))cv.releasePointerCapture(d.id);
 cv.style.cursor=tool==='move'?'default':'crosshair';dirty=true
}
function dragTo(p){
 let d=drag;d.end=p;
 if(d.draw){let q=world(p);if(D(q,d.line.at(-1))>6/zoom)d.line.push(q)}
 if(d.pan){if(battleView)battleView.waiting=false;pan=P(d.pan.x+p.x-d.p.x,d.pan.y+p.y-d.p.y);view()}
 dirty=true
}
cv.oncontextmenu=e=>e.preventDefault();
cv.onauxclick=e=>e.preventDefault();
cv.addEventListener('mousedown',e=>{if(e.button===1)e.preventDefault()});
cv.onwheel=e=>{e.preventDefault();if(drag)return;if(battleView)battleView.waiting=false;let p=pointer(e);zoomBy(e.deltaY>0?.85:1.18,p.x,p.y);$('hover').hidden=true};
cv.onpointerdown=e=>{
 if(drag||e.button>2)return;
 let p=pointer(e);$('hover').hidden=true;
 if(e.button===2){
 if(tool==='barrage'){selectTool('move');return}
 if(!battleView&&!show.clean){give('move',[commandPoint(p)])}
 return
 }
 e.preventDefault();
 const moving=e.button===1||show.clean||battleView,draw=!moving&&tool!=='move';
 drag={id:e.pointerId,p,end:p,shift:e.shiftKey,pan:moving?P(pan.x,pan.y):null,box:!moving&&!draw,draw,line:[world(p)],mode:tool,badge:atHit(p)};
 cv.setPointerCapture(e.pointerId);cv.style.cursor=moving?'grabbing':'crosshair';dirty=true
};
cv.onpointermove=e=>{
 let p=pointer(e),q=world(p);
 if(drag){if(e.pointerId===drag.id)dragTo(p);return}
 if(battleView){$('hover').hidden=true;return}let b=atHit(p),el=$('hover'),t=land[I(q.x,q.y)],txt='';
 if(gateAt(p)){txt=gateNames[gateAt(p).i]+'侧进场点 · 点击指定所选群的部署与补员入口'}else if(b){
 let {g,ghost}=b;txt=(g.s?'红':'蓝')+pad(g.id+1)+'  '+(g.s?'敌方战斗群':g.name)+'\n'+(ghost?'最后情报  '+timeStr(g.seen):g.s?'已发现 '+g.detected+' 个小组':g.units.length+' 个小组  ·  '+status(g)+'  ·  战力 '+stat(g,'hp')+'%\n组织度 '+orgText(g)+'（'+orgValue(g)+'%）')+(b.u?' · '+b.u.type.name+' · '+terrainNames[tileAt(b.u)]+' '+round(factor(b.u.k,tileAt(b.u))*100)+'%':'')
 if(!g.s&&g.units.some(u=>u.blocked&&u.k!==0))txt+='\n敌占格前停驻 · 等待通路';
 }else if(!show.clean&&objectiveAt(p)){
 let flag=objectiveAt(p);txt=(flag.home==null?'据点 ':flag.home?'敌后枢纽 ':'我方枢纽 ')+keys[flag.id]+'  ·  '+(inSight(flag)&&flag.contested?'争夺中':flag.owner===-1?'中立':flag.owner?'红方占领':'蓝方占领')+(flag.home==null?'\n独占每 5 秒 +1 分':flag.home?'\n夺取后我方每 5 秒 +1 分':'\n失守后敌方每 5 秒 +1 分')+'  ·  右键前往'
 }else if(zoom>=1){
 let a=near(q),typ=tileAt(q);txt=(biome===3&&typ===5?'深水湖 · 禁行':terrainNames[typ])+'  ·  高程 '+round(height(q.x,q.y)*5)+' m\n'+round(q.x*10)+' / '+round(q.y*10)+' m'+' · '+(inSight(q)?'当前可见':known[mistIndex(q)]?'失去视野':'未探索')+(show.control&&inSight(q)&&!a.wet?'\n'+(a.owner<0?'':a.owner?'红方':'蓝方')+(a.owner<0?'中立':a.owner===a.link?'控制':'失联'):'');
 if(show.grid||typ===5||show.contour)txt+='\n'+spec.map((r,k)=>r[6]+' '+(factor(k,typ)?round(factor(k,typ)*100)+'%':'禁行')).map((v,i)=>v+(i%2?'\n':'   ')).join('').trim();
 }
 el.hidden=!txt;if(txt){el.textContent=txt;el.style.left=clamp(p.x+16,5,w-225)+'px';el.style.top=clamp(p.y+16,5,h-155)+'px'}
};
cv.onpointerleave=()=>$('hover').hidden=true;
cv.onpointercancel=stopDrag;
cv.onlostpointercapture=e=>{if(e.pointerId===drag?.id)stopDrag()};
window.addEventListener('blur',stopDrag);
cv.onpointerup=e=>{
 if(!drag||drag.id!==e.pointerId)return;
 let p=pointer(e),d=drag;dragTo(p);stopDrag();
 if(d.pan)return;
 if(d.draw&&d.mode==='barrage'){setBarrage(zoneFrom(d));return}
 if(d.draw){if(d.mode==='flank'&&d.line.length<2){toast('按住左键画出穿插路线');return}give(d.mode,d.line.length<2?[commandPoint(p)]:d.line);return}
 if(D(p,d.p)>=5){selectArea(d,e);return}
 const gate=gateAt(p);if(gate){setGate(gate.i);return}
 if(d.badge){if(!d.badge.g.s)choose(d.badge.g.id,d.shift||e.shiftKey);else toast('右键下达移动命令，接敌后自动开火')}
};
cv.ondragover=e=>{if(dragK>=0)e.preventDefault()};
cv.ondrop=e=>{e.preventDefault();let b=atHit(pointer(e));if(dragK<0)return;if(b&&!b.g.s)add(dragK,b.g);else toast('请将卡牌拖到蓝方兵牌或底部编组卡')};
window.addEventListener('keydown',e=>{
 let k=e.key.toLowerCase();
 if(!$('modal').hidden){if(k==='escape')closeBox();return}
 if(e.ctrlKey||e.metaKey||e.altKey||e.repeat)return;
 if(drag&&k==='escape'){stopDrag();selectTool('move');return}
 if(drag&&k!==' ')return;
 if(k===' '){e.preventDefault();$('run').click();return}
 if(k==='q'){if(e.shiftKey)setBarrage(null);else selectBarrage();return}
 if(k==='p'){setPilot(!sim.pilot);return}if(k==='j'){toggleBattle();return}if(k==='k'&&battleView){watchBattle(true);return}if(k==='escape'&&battleView){leaveBattle();return}if(k==='tab'){e.preventDefault();expandMap();return}if(k==='n'){openMapPanel();return}if(k==='o'){$('projection').click();return}
 if(k==='escape'){drag=null;selectTool('move');dirty=true;return}
 if(+k&&allied()[k-1]){choose(k-1,e.shiftKey);return}
 let m={a:'advance',d:'flank',m:'move',s:'idle',r:'retreat',z:'undo'}[k];if(m)selectTool(m);
 let id={t:'contour',b:'clean',f:'fit',g:'grid',v:'control',h:'help'}[k];if(id)$(id).click()
});
let last=0,acc=0;
function frame(now){
 let dt=Math.min(.4,(now-last)/1000);last=now;
 if(!sim.paused){acc+=dt*sim.speed;let advanced=false;while(acc>=.2&&!sim.paused){tick();acc-=.2;advanced=true}if(advanced){if(battleView?.waiting&&sim.shots.some(q=>q.visible&&sim.t-q.t<.7))watchBattle();dirty=true;hud();if(sim.end)finish()}}
 if(!sim.paused&&!show.clean)dirty=true;if(dirty)draw();requestAnimationFrame(frame)
}
window.addEventListener('resize',resize);
prepare(16,74219,3,false);reset();resize();opening();mapMeta();selectTool('move');hud();warmSprites();requestAnimationFrame(frame);

document.fonts.load('12px Field12','战场 A01').then(()=>{guideKey=radarKey='';dirty=true});
