// Store readiness as a fraction (0–100). Changing the roster preserves that
// fraction. Shock and recovery spend real points against the live maximum.
function frontStrength(g){
 let present=0,full=0;
 for(const n of g.goal)full+=n;
 for(const u of g.units)if(!u.spawn&&u.hp>0)present++;
 return {present,full,ratio:full?Math.min(1,present/full):0}
}
function orgAverage(kinds){
 let total=0,n=0;
 for(let k of kinds)if(catalog[k].org){total+=catalog[k].org;n++}
 return n?2*round(total/(2*n)):0
}
function orgMax(g){return orgAverage(g.units.map(u=>u.m))}
function orgPoints(g){return g.org*orgMax(g)/100}
function orgText(g){let m=orgMax(g);return m?round(m*g.org/100)+'/'+m:'—'}
const orgRule={warn:40,breakAt:20,ready:60,cooldown:3,lossFactor:.75,recoveryFactor:2};
function orgState(g){return g.rally?'就地重整':'自动撤退'}
function orgValue(g){return g.org>orgRule.warn&&g.org<orgRule.warn+1||g.org>orgRule.breakAt&&g.org<orgRule.breakAt+1?Math.ceil(g.org):floor(g.org)}
function orgColor(g){return g.org<=orgRule.breakAt?'#ff8269':g.org<=orgRule.warn?'#ffc06e':'#a4d7b0'}
function orgMeter(g){
 const n=orgValue(g),color=orgColor(g);
 return '<div class="metric organization" title="实到型号取平均，补给不计。降至上限 20% 撤退，在后方重整并恢复至 60% 后待命。">组织度<span class="bar"><i style="width:'+(orgMax(g)?n:0)+'%;background:'+color+'"></i></span><b style="width:auto;color:'+color+'">'+orgText(g)+'</b></div>'
}
function orgLockMessage(){toast('组织度过低，就近重整并恢复至 60% 后可重新下令')}
function removeEncircled(g,losses){
 const a=sim.sides[g.s],gone=new Set(losses);
 for(let u of gone){registerCell(u,null);u.hp=0}
 a.loss+=gone.size;g.units=g.units.filter(u=>!gone.has(u));
 if(g.units.length)return;
 a.money+=costOf(g.queue.map(q=>q.m));
 g.queue=[];g.roster.fill(0);g.goal.fill(0);g.auto=false;g.active=false;
 g.routed=false;g.rally=false;g.destroyed=true;g.org=0;
 g.task='idle';g.line=[];g.seen=-100;g.visible=false;g.contact=false;
 if(!g.s){let msg=g.name+' · 退路被切断，全群覆灭';report(msg);toast(msg)}
}
// A control link is a continuous friendly land route to the rear. A unit
// in a contested cell can still step out onto a linked neighbouring cell.
function hasExit(u){
 const s=u.g.s,n=u.cell||near(u);
 if(n.link===s||n.nb.some(v=>v.link===s))return true;
 if(!canSwim(u.k))return false;
 // A ford may join two friendly banks even when the road link is cut.
 let queue=[n],seen=new Set(queue);
 for(let i=0;i<queue.length;i++){
  let p=queue[i];
  for(let m of p.adj){
   if(seen.has(m)||(!m.wet&&m.owner!==s))continue;
   if(m.link===s)return true;
   seen.add(m);queue.push(m)
  }
 }
 return false
}
function fallbackPath(u,reserved){
 const s=u.g.s,base=bases[s],enemy=occupants[1-s],start=u.cell||near(u);
 const queue=[start],prev=new Map([[start,null]]);
 const goal=Math.max(24,u.rearStart-65);
 let best=null,score=Infinity;
 for(let i=0;i<queue.length&&i<460;i++){
  const n=queue[i],back=D(n,base);
  if(n.link===s&&!reserved.has(n)&&!enemy.has(n)&&!n.wet){
   let safe=true;
   for(let f of sim.sides[1-s].groups){
    if(f.units.some(v=>combat(v)&&v.spotted&&v.hp>0&&abs(v.x-n.x)<77&&D(v,n)<77)){safe=false;break}
   }
   let value=D(u,n)+Math.max(0,back-goal)*4+(safe?0:220)+(n.t===6?45:0);
   if(value<score){score=value;best=n}
   if(safe&&back<=goal&&n.t!==6)break
  }
  for(let e of n.edges){
   let m=e.to;
   if(prev.has(m)||enemy.has(m)||!isFinite(e.weights[u.k])||(!m.wet&&m.owner!==s))continue;
   if(n===start&&!canSwim(u.k)&&!clear(u,m))continue;
   prev.set(m,n);queue.push(m)
  }
 }
 if(!best)return null;
 let path=[];for(let n=best;n!==start;n=prev.get(n))path.push(n);
 return {point:best,path:path.reverse()}
}
function reviewRetreat(g){
 let core=g.units.filter(u=>!u.spawn&&u.k!==5);
 if(!core.length)core=g.units;
 let trapped=core.filter(u=>!hasExit(u));
 // Confirm against a fresh control update. Friendly congestion never counts.
 if(trapped.length){
  if(g.pocketSince==null)g.pocketSince=sim.t;
  if(sim.t-g.pocketSince>=1){
   removeEncircled(g,trapped.length===core.length?g.units:trapped);
   if(g.destroyed)return false
  }
 }else g.pocketSince=null;
 let reserved=new Set(),points=[],arrived=true;
 for(let u of g.units){
  let f=u.fallback;
  if(!f||f.point.link!==g.s||reserved.has(f.point)||f.path.some(n=>!n.wet&&n.owner!==g.s)||
     (u.blocked||g.contact&&!f.path.length)||(!f.path.length&&D(u,f.point)>14)){
   f=u.fallback=fallbackPath(u,reserved);
   u.path=f?f.path:[];u.dest=f?.point||null;u.blocked=false
  }
  if(!f){arrived=false;continue}
  reserved.add(f.point);points.push(f.point);
  if(D(u,f.point)>14||u.cell?.link!==g.s)arrived=false
 }
 if(points.length)g.line=[center(points,g)];
 if(arrived&&!g.rally&&!g.s)report(g.name+' · 已就近重整');
 g.rally=arrived&&!g.contact;
 return true
}
function moveFallback(g){
 for(let u of g.units){
  let f=u.fallback;
  if(!f||!f.path.length)continue;
  let next=f.path[0];
  if((!next.wet&&next.owner!==g.s)||occupants[1-g.s].has(next)){u.blocked=true;continue}
  u.path=f.path;march(u);f.path=u.path
 }
}
function beginFallback(g){
 command(g,'retreat',[P(g.x,g.y)]);
 g.routed=true;g.rally=false;g.forming=false;g.reviewRetreat=0;g.lastFight=sim.t;g.pocketSince=null;
 for(let u of g.units){u.fallback=null;u.rearStart=D(u,bases[g.s]);u.evasion=null}
 if(!g.s){
 // Invalidate pre-retreat commands only for this group, preserving other selections.
 orders=orders.map(list=>list.filter(r=>r.g!==g)).filter(list=>list.length);
 let msg=g.name+' · 组织度 '+orgValue(g)+'%，自动撤退';
 report(msg);toast(msg);
 if(sel.includes(g.id)&&chosen().every(a=>a.routed)){stopDrag();if(!show.clean)selectTool('move')}
 }
}
function updateOrg(g,lost,capacity){
 if(g.destroyed)return;
 const rule=orgRule,home=g.units.every(u=>D(u,bases[g.s])<49);
 const pressure=g.contact||g.hitLoss>0||lost>0;
 const scale=100/(orgMax(g)||100);
 if(pressure){
 g.lastFight=sim.t;
 const fatigue=g.contact?(g.cut?.32:.16):0;
 const shock=36*g.hitLoss/Math.max(1,capacity)+6*lost;
 g.org=clamp(g.org-(fatigue*.2+shock)*rule.lossFactor*scale,0,100);
 }else if(sim.t-g.lastFight>=rule.cooldown){
 const recovery=g.rally?1.8:home?1.8:g.cut?0:g.task==='retreat'?.3:.65;
 g.org=Math.min(100,g.org+recovery*.2*rule.recoveryFactor*scale)
 }
 if(g.org>rule.warn+5)g.warned=false;
 if(!g.routed&&g.units.length&&g.org<=rule.breakAt)beginFallback(g);
 if(!g.routed&&g.org<=rule.warn&&!g.warned&&g.units.length){
 g.warned=true;
 if(!g.s)report(g.name+' · 组织度低，降至 20% 将撤退')
 }
 if(!g.routed)return;
 if(!g.units.length){g.routed=false;g.rally=false;command(g,'idle',[]);return}
 if(sim.t>=g.reviewRetreat){
  g.reviewRetreat=sim.t+1;
  if(!reviewRetreat(g))return
 }
 if(g.rally&&g.org>=rule.ready&&sim.t-g.lastFight>=rule.cooldown){
 for(let u of g.units){u.fallback=null;u.spawn=false}
 g.routed=false;g.rally=false;command(g,'idle',[]);
 if(!g.s)report(g.name+' · 重整完成，等待新命令')
 }
}
