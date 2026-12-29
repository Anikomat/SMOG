const spec=[
 ['步兵组',20,100,6.2,60,14,'步兵','适应森林、城镇，近距离占点，克制侦察'],
 ['机步组',40,115,9,90,16,'机步','擅长压制步兵，正面对抗坦克较弱'],
 ['坦克组',70,135,8.2,120,19,'装甲','克制机步，对分散步兵效率较低'],
 ['侦察组',25,90,11,50,12,'侦察','扩大观察范围，适合袭击火炮及补给车'],
 ['火炮组',60,95,6.5,420,24,'炮兵','远程压制步兵，对坦克伤害较低'],
 ['补给组',30,90,10,0,0,'补给','往返基地补充弹药，脱战后维修']
];
const modeName={move:'移动',flank:'穿插',advance:'推进',retreat:'撤退',idle:'待命'},pad=n=>String(n).padStart(2,'0'),timeStr=t=>pad(floor(t/60))+':'+pad(floor(t%60));
let sim,sel,orders,gameRand;
function report(msg){sim.events.unshift([timeStr(sim.t),msg]);sim.events.length=Math.min(sim.events.length,50)}
function unit(g,m,p){
 const type=catalog[m],k=type.k;
 let id=1;while(g.units.some(v=>v.id===id))id++;let u={id,x:p.x,y:p.y,g,k,m,type,hp:type.hp,ammo:100,cargo:type.cargo,back:false,path:[],dest:null,weapons:makeSlots(type,gameRand()),spawn:false,target:null};
 u.yaw=u.aim=g.s?pi:0;u.prev=P(u.x,u.y);u.fired=-50;u.travel=0;g.units.push(u);return u
}
function makeGroup(s,name,kinds,x,y,icon,task='idle',lane=1){
 let gs=sim.sides[s].groups,g={org:100,routed:false,rally:false,warned:false,hitLoss:0,lastFight:-1e5,id:gs.length,s,name,icon,x,y,units:[],roster:modelCounts(),goal:spec.map(()=>0),auto:true,feed:true,active:true,weight:1,task:'idle',line:[],lane,queue:[],contact:false,adv:50,cut:false,visible:!s,last:P(x,y),seen:-100};
 gs.push(g);
 let width=Math.min(5,kinds.length),depth=Math.ceil(kinds.length/width);
 kinds.forEach((k,i)=>{adjustRoster(g,k,1);unit(g,k,dry(P(x+(floor(i/width)-(depth-1)/2)*18*(s&&!classic?-1:1),y+(i%width-(width-1)/2)*18)))});
 if(task!=='idle')command(g,task,[objectives[lane]]);return g
}
let incomeMultiplier=1;
function reset(){
 guideKey=radarKey='';
 directGrid.build([]);for(let grid of supportGrid)grid.build([]);
 leaveBattle(false);acc=0;gameRand=rng(154);sel=[0];orders=[];
 sim={pilot:false,t:0,ticks:0,speed:1,paused:true,started:false,heat:0,spark:[],events:[],shots:[],end:'',sides:[0,1].map(()=>({money:2160,groups:[],score:0,budget:65,manual:false,weights:objectives.map(()=>1),spent:0,loss:0,rate:0}))};
 for(let n of hex){n.owner=!classic&&abs(n.x-objectives[1].axis)<hx*.55?-1:n.x<river(n.y)?0:1;n.link=n.owner}
 for(let b of objectives){b.owner=b.home??-1;b.cap=b.owner===0?1:b.owner===1?-1:0;b.contested=false}
 // Empty command slots have no roster, vision, control power or paid orders.
 for(let s=0;s<2;s++){sim.sides[s].entries=buildEntries(s);openGroup(s)}
 indexUnits();
 report('双方零兵力开局 · 选择单位卡或编制工坊组建部队');refreshControl();resetVision();
}
const allied=()=>sim.sides[0].groups,focus=()=>allied()[sel[0]],chosen=()=>sel.map(i=>allied()[i]),combat=u=>u.k<4;
function center(arr,backup){if(!arr.length)return P(backup.x,backup.y);let x=0,y=0;for(let u of arr){x+=u.x;y+=u.y}return P(x/arr.length,y/arr.length)}
function command(g,task,line){
 if(g.routed||g.destroyed)return false;
 if(groupLocked(g)&&task!=='retreat'&&!(task==='idle'&&g.task==='retreat'))return false;
 clearPlan(g);g.waiting=false;g.until=0;g.task=task;g.line=line.map(p=>P(p.x,p.y));g.lane=nearestLane(line[0]||g);g.revision=(g.revision||0)+1;
 g.units.forEach(u=>{u.dest=null;u.path=[];u.post=null});
 g.autoFront=task==='advance'&&line.length===1&&line[0]===objectives[g.lane];
 g.sector=null;
 if(g.autoFront)postSector(g,openSector(g,g.lane))
}
function nearestLane(p){
 let best=0,d=D(p,objectives[0]);
 for(let i=1;i<objectives.length;i++){const v=D(p,objectives[i]);if(v<d){best=i;d=v}}
 return best
}
function linePoint(l,t){
 if(l.length===1)return l[0];let sum=0,d=[];for(let i=1;i<l.length;i++){let v=D(l[i],l[i-1]);d.push(v);sum+=v}
 let k=t*sum;for(let i=0;i<d.length;i++){if(k<=d[i])return P(lerp(l[i].x,l[i+1].x,k/(d[i]||1)),lerp(l[i].y,l[i+1].y,k/(d[i]||1)));k-=d[i]}return l.at(-1)
}
function targetFor(u){
 let g=u.g;
 if(g.plan?.flank)return u.dest;
 if(g.plan&&combat(u)){
 if(g.waiting&&u.spawn)return null;
 if(u.spawn&&(D(u,g)<55||u.slot&&D(u,u.slot)<30))u.spawn=false;
 if(u.slot)return g.line.length>1?u.slot:firingPosition(u,u.slot)
 }
 if(g.plan&&u.k===4)return u.slot;
 let base=bases[g.s];
 if(u.k===5&&g.task!=='retreat')return rearPosition(u);
 if(g.waiting&&u.spawn)return null;
 if(g.task==='retreat')return D(u,base)<42?null:dry(base);
 if(!g.line.length)return u.spawn?dry(g):null;
 return firingPosition(u,formationPost(u))
}
function refreshControl(){
 let power=new Float32Array(hex.length);
 for(let side of sim.sides)for(let g of side.groups){
 let v=g.units.filter(u=>u.k!==5&&!u.spawn),p=center(liveRole(g,"advance").length?liveRole(g,"advance"):v.length?v:g.units.filter(u=>!u.spawn),g);g.x=p.x;g.y=p.y;
 for(let u of g.units)if(combat(u)){
 if(inRiver(u.x,u.y))continue;let h=dry(u),w=(g.s?-1:1)*(u.k===2?1.4:1);
 power[h.id]+=w*4;for(let a of h.nb){power[a.id]+=w;for(let b of a.nb)power[b.id]+=w*.27}
 }}
 for(let n of hex){n.link=-1;if(power[n.id])n.owner=power[n.id]>0?0:1}
 for(let s=0;s<2;s++){
 let b=dry(bases[s]);b.owner=s;b.link=s;let q=[b];
 for(let i=0;i<q.length;i++)for(let n of q[i].nb)if(n.owner===s&&n.link===-1){n.link=s;q.push(n)}

 for(let g of sim.sides[s].groups){
 let prev=g.cut;g.cut=!!g.units.length&&!g.units.some(u=>!u.spawn&&u.k!==5&&!inRiver(u.x,u.y)&&dry(u).link===s)&&g.units.some(u=>!u.spawn&&u.k!==5);
 if(g.cut!==prev&&!s)report(g.name+(g.cut?' 补给中断':' 恢复连接'));

 }}
}
function counts(g,k){return g.units.filter(u=>u.k===k).length+g.queue.filter(q=>q.k===k).length}
function buy(g,m,extra=false){
 const {k,price}=catalog[m];
 if(g.destroyed)return false;
 let a=sim.sides[g.s];if(a.money<price||g.cut)return false;
 a.money-=price;if(extra)adjustRoster(g,m,1);g.queue.push({k,m,time:2+price*.03});return true
}
function manage(g){
 if(g.destroyed)return;
 if(g.routed){moveFallback(g);return}
 assignRoles(g);
 for(let q of g.queue.slice(0,2)){
 if(q&&!g.cut&&(q.time=Math.max(0,q.time-.2))<=0){
 let at=deploymentCell(g);g.entryBlocked=!at;if(at){
 let u=unit(g,q.m,at);registerCell(u,near(u));u.spawn=!(g.forming&&!g.s&&!sim.pilot);g.queue.splice(g.queue.indexOf(q),1);
 if(!g.s)report(g.name+' · '+catalog[q.m].name+(g.task==='idle'?'已就绪':'已出发'))}
 }
 }
 if(g.auto&&!g.cut&&sim.ticks%25===(g.id*7+floor(sim.ticks/25)*3)%25&&g.queue.length<2){
 const have=fieldCounts(g);let k=g.roster.findIndex((v,m)=>v>have[m]);if(k>=0)buy(g,k)
 }
 if(holdForAssembly(g)){for(let u of g.units)if(u.diversion?.length){u.path=u.diversion;march(u)}return}
 if(g.plan?.flank){assignRoles(g);prepareColumn(g)}
 let fighters=g.units.filter(combat);
 if(g.auto&&g.line.length&&g.task!=='retreat'&&g.goal.slice(0,4).reduce((t,v)=>t+v,0)>=3&&fighters.length===0&&!g.waiting){g.waiting=true;g.until=sim.t+75}
 if(g.waiting&&(fighters.length>=rejoinStrength(g)||!g.auto||sim.t>g.until&&fighters.length)){
 g.waiting=false;for(let v of fighters){v.spawn=false;v.dest=null}
 }
 for(let u of g.units){
 if(g.forming&&g.task==='idle'&&!u.diversion){if(!g.s&&!sim.pilot)u.spawn=false;continue}
 if(g.forming&&!g.s&&!sim.pilot&&g.task!=='retreat'){
  u.spawn=false;
  if(!nearEntry(u))g.forming=false
 }
 if(u.spawn&&!g.waiting&&(!g.line.length||D(g,bases[g.s])>65)&&D(u,g)<48)u.spawn=false;
 if(u.k===5&&g.feed){
 if(u.back&&D(u,bases[g.s])<23){u.cargo=u.type.cargo;u.back=false;u.dest=null}
 if(!u.back&&!g.cut)for(let v of g.units)if(v.k!==5&&D(u,v)<64){
 let n=Math.min(100-v.ammo,u.cargo,1.8*u.type.transfer);u.cargo-=n;v.ammo+=n;
 if(!g.contact&&u.cargo>1&&v.hp<v.type.hp){v.hp=Math.min(v.type.hp,v.hp+.135*u.type.repair);u.cargo-=.09}
 }
 if(u.cargo<1)u.back=true
 }
 if(!g.cut&&g.feed&&u.k!==5&&D(u,bases[g.s])<53&&u.ammo<100)u.ammo=Math.min(100,u.ammo+1);
 if((u.incoming||u.response)&&selfDefense(u))continue;
 if(!g.plan?.flank&&avoidThreat(u)){u.diversion=null;continue}
 if(u.diversion){
  let stop=u.diversion.at(-1);
  if(stop&&!occupants[1-g.s].has(stop)){
   u.path=u.diversion;march(u);
   if(u.path.length&&!u.blocked)continue
  }
  u.diversion=null;u.path=[];
  if(!u.parkedFor)u.dest=null;
  continue
 }
 if(g.plan?.flank){columnMove(u);continue}
 if(u.parkedFor&&(u.parkedFor!==u.dest||roomAt(g.s,u.parkedFor))){
  u.parkedFor=null;u.dest=null
 }
 if(u.fireStep){
  if(canEngage(u)&&u.fireMark?.spotted&&u.fireMark.hp>0&&sim.t<u.fireUntil&&D(u,u.fireStep)>1){
   u.path=[u.fireStep];u.dest=null;march(u);continue
  }
  u.fireStep=null;u.fireMark=null;u.path=[];u.dest=null
 }
 if(sim.ticks%6===g.id%6||!u.dest){
 let dest=targetFor(u);if(dest!==u.dest){u.path=dest&&dest!==u.cell?plannedRoute(u,dest):[];u.dest=dest}
 }
 u.blocked=false;
 if(!u.path.length)continue;
 if(u.k===5&&exposedTruckStep(u))continue;
 if(!inRiver(u.x,u.y)&&g.task!=='retreat'&&u.target?.hp>0&&combat(u)&&u.ammo>=.5){
 let d=D(u,u.target);
 if(!(g.plan?.advance&&g.line.length>1)&&canEngage(u)&&d<=Math.min(u.type.ideal,engagementRange(u,u.target)*.92)&&D(u.path[0],u.target)<d)continue
 }
 march(u)
 }
 if(!g.routed&&g.task==='retreat'&&g.units.every(u=>D(u,bases[g.s])<49))command(g,'idle',[])
}
// Each bucket covers the query cell and its eight neighbours, in original
// unit order. Exact distance and occlusion tests still decide every shot.
function proximityGrid(width,observers=false){
 const cells=new Map(),empty=[];
 const key=p=>floor(p.y/width)*65536+floor(p.x/width);
 return {
  build(groups){
   for(let cell of cells.values())cell.length=0;
   for(let g of groups)for(let u of g.units){
    const origin=key(u),reach=observers?u.type.sight:width;
    const left=observers?floor((u.x-reach)/width)-floor(u.x/width):-1;
    const right=observers?floor((u.x+reach)/width)-floor(u.x/width):1;
    const top=observers?floor((u.y-reach)/width)-floor(u.y/width):-1;
    const bottom=observers?floor((u.y+reach)/width)-floor(u.y/width):1;
    for(let row=top*65536;row<=bottom*65536;row+=65536)for(let i=left;i<=right;i++){
     const n=origin+row+i;
     let cell=cells.get(n);
     if(!cell)cells.set(n,cell=[]);
     cell.push(u)
    }
   }
  },
  near(p){return cells.get(key(p))||empty}
 }
}

const supportGrid=[proximityGrid(180),proximityGrid(180)];
function fight(s,us,vs){
 directGrid.build(sim.sides[1-s].groups);
 let a=sim.sides[s],eng=objectives.map(()=>0);
 for(let u of us){

 u.target=null;
 for(const slot of u.weapons){slot.cd-=.2;slot.score=0;slot.target=null}
 if(u.hp<=0||!u.weapons.length||u.g.task==='retreat'||u.g.routed||inRiver(u.x,u.y)||u.ammo<.5||u.response?.kind==='evade')continue;
 if(u.k!==4||u.weapons.length>1)acquireWeapons(u,eng)
 }
 const guns=[];
 for(const u of us){
  if(u.hp<=0)continue;
  for(const slot of u.weapons){
   if(slot.spec.indirect){if(slot.cd<=1e-8)guns.push(u)}
   else if(slot.target)discharge(u,slot,slot.target,a)
  }
 }
 guns.sort((a,b)=>a.weapons[0].cd-b.weapons[0].cd);
 for(const u of guns){
 let v=null;
 if(u.g.routed||u.response?.kind==='evade'||sim.ticks<(u.g.nextGunTick||0))continue;
 if(!inRiver(u.x,u.y)&&u.g.active&&a.budget&&u.ammo>=3&&u.g.task!=='retreat'){
 if(a.zone)v=areaAim(u,a.zone);
 else {let best=0;for(let t of vs){
 if(t.hp<=0||!t.spotted||abs(t.x-u.x)>u.type.range||abs(t.y-u.y)>u.type.range)continue;
 let lane=nearestLane(t),distance=D(t,u);if(distance>u.type.range||distance<60)continue;
 let weight=a.manual?a.weights[lane]:1+eng[lane];let value=weight*matchup[4][t.k]*(.5+gameRand());if(value>best){v=t;best=value}
 }}}
 if(v)discharge(u,u.weapons[0],v,a)
 }
}
function updateFlags(units){
 for(let b of objectives){
 let n=units.map(us=>us.filter(u=>combat(u)&&!u.g.routed&&abs(u.x-b.x)<57&&abs(u.y-b.y)<57&&D(u,b)<57&&!inRiver(u.x,u.y)).length),prev=b.owner;
 b.contested=!!(n[0]&&n[1]);if(!b.contested&&(n[0]||n[1]))b.cap=clamp(b.cap+(n[0]?1:-1)*.025,-1,1);
 if(abs(b.cap)<.001)b.owner=-1;
 if(b.cap>=.999)b.owner=0;if(b.cap<=-.999)b.owner=1;
 if(b.owner!==prev)report('据点 '+keys[b.id]+[' 恢复中立',' 由我方占领',' 被敌方占领'][b.owner+1]);
 if(b.owner>=0&&b.owner!==b.home&&!b.contested&&sim.ticks%25===0)sim.sides[b.owner].score++
 }}
// Both commanders use the same reserve, reinforcement and fire policy.
function commandAI(s,joining=false){
 const side=sim.sides[s],gs=side.groups;
 reviewSectors(s);
 const l=chooseFront(s);
 // Keep a garrison on secured ground and commit a fresh wing elsewhere.
 const available=gs.filter(g=>g.autoFront&&!g.plan&&!g.routed&&!g.waiting&&!g.destroyed&&!g.cut&&g.task==='advance');
 let attack=objectives[l];
 if(attack.owner!==s||attack.contested){
  let mobile=available.filter(g=>{
   let home=objectives[g.lane];
   return g.lane!==l&&home.owner===s&&!home.contested&&!groupLocked(g)&&!g.contact&&g.org>=55&&
    sim.t>=(g.transferAfter||0)&&g.units.filter(combat).length>=4&&
    available.some(f=>f!==g&&f.lane===g.lane&&f.units.some(u=>combat(u)&&D(u,home)<57))
  }).sort((a,b)=>D(a,attack)-D(b,attack))[0];
  if(mobile&&command(mobile,'advance',[attack])!==false){
   mobile.transferAfter=sim.t+60;
   if(!s)report('AI · '+mobile.name+' 转攻 '+keys[l])
  }
 }
 if(!joining&&sim.t>=30&&side.money>=costOf(formations[0].kinds)){
  let main=available.filter(g=>g.lane===l&&!g.queue.length).sort((a,b)=>b.org-a.org)[0];
  if(main){
   let k=gameRand()<.65?1:2;
   if(side.money>=costOf(formations[0].kinds)+spec[k][1])buy(main,k,true)
  }
 }
 side.budget=sim.heat>.3?80:50;
}
const income=(heat=sim.heat)=>(180+1080*heat)*incomeMultiplier;
function tick(){
 sim.ticks++;sim.t=sim.ticks/5;sim.heat*=.989;
 indexUnits();
 if(sim.ticks%60===30){commandAI(1);if(sim.pilot)commandAI(0)}
 else if(sim.pilot&&sim.joinPilot)commandAI(0,true);
 if(sim.ticks===1||sim.ticks%25===0)buildForces(1);
 if(sim.pilot&&(sim.joinPilot||sim.ticks%25===0))buildForces(0);
 sim.joinPilot=false;
 supportGrid[1].build(sim.sides[1].groups);
 for(let a of sim.sides){
 a.money+=income()/300;
 for(let g of a.groups){for(let u of g.units){u.prev.x=u.x;u.prev.y=u.y}manage(g);g.contact=false;g.hitLoss=0}
 separateStops(a);
 supportGrid[a===sim.sides[0]?0:1].build(a.groups);
 for(let g of a.groups)for(let u of g.units)orient(u)
 }
 let units=sim.sides.map(a=>{let list=[];for(let g of a.groups)for(let u of g.units)list.push(u);return list});
 resolveShells(units);spotTargets();
 fight(0,units[0],units[1]);fight(1,units[1],units[0]);
 for(let s of sim.sides)for(let g of s.groups)trackContact(g);
 sim.shots=sim.shots.filter(q=>sim.t-q.t<q.life);
 for(let a of sim.sides)for(let g of a.groups){
 let before=g.units.length,capacity=g.units.reduce((n,u)=>n+u.type.hp,0);g.units=g.units.filter(u=>{if(u.hp>0)return true;registerCell(u,null);return false});
 if(before!==g.units.length){
 a.loss+=before-g.units.length;
 if(!g.s)report(g.name+' 损失 '+(before-g.units.length)+' 组'+(g.auto?'，等待补员':''));
 if(!g.units.length){const entry=gateOrder(g)[0];g.x=entry.x;g.y=entry.y;g.cut=false;if(g.visible){g.seen=-100;g.visible=false}}
 }
 updateOrg(g,before-g.units.length,capacity);
 assignRoles(g);
 if(g.contact){
 let force=t=>supportGrid[t].near(g).reduce((sum,u)=>sum+((t===g.s||u.spotted)&&D(u,g)<132?u.hp*u.type.power:0),0);
 let f=force(g.s);g.adv=round(100*f/(f+force(1-g.s)+.001))
 }}
 if(sim.ticks%3===0)refreshShroud();
 updateFlags(units.map(a=>a.filter(u=>u.hp>0)));
 if(sim.ticks%5===0){
 refreshControl();sim.spark.push(sim.heat);if(sim.spark.length>50)sim.spark.shift();
 for(let a of sim.sides){a.rate=a.rate*.9+a.spent*6;a.spent=0}
 }
 let [a,b]=sim.sides.map(s=>s.score);
 if((Math.max(a,b)>=300||sim.t>=1500)&&a!==b){sim.paused=true;sim.end=a>b?'蓝方胜利':'红方胜利'}
}
