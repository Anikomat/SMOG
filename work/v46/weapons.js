// Game values per burst. Armour columns use the six catalog classes.
const fireProfiles={
 rifle:[1,.05,0,.25,.15,1], mg:[1,.09,0,.34,.2,1.1],
 hmg:[1,.44,0,.85,.55,1.18], auto:[1.07,1,.17,1.25,1.1,1],
 rocket:[0,1,1.12,.91,.87,.55], missile:[0,1.02,1.32,.8,.86,.4],
 cannon:[.55,1.25,1,.94,1.06,.85], light:[.86,1.1,.55,1.08,1,.96]
};
const tracePatterns={rifle:[4,.085,.21],mg:[6,.058,.19],hmg:[4,.078,.23],auto:[3,.126,.26],rocket:[1,0,.53],missile:[1,0,.96],cannon:[1,0,.29],light:[1,0,.32],shell:[1,0,1]};
function arm(name,kind,range,damage,cycle,accuracy,moving,cost=1,min=0){
 return Object.freeze({name,kind,range,damage,cycle,accuracy,moving,cost,min,vs:fireProfiles[kind],indirect:kind==='shell'})
}
const rifle74=arm('AK-74 步枪','rifle',60,13,2,.78,.72);
const guard74=arm('AKS-74 自卫','rifle',44,5,2.4,.72,.72,.5);
const coax=arm('PKT 机枪','mg',54,5,1.6,.77,.8,.5);
const kpvt=range=>arm('KPVT 14.5','hmg',range,11,1.8,.78,.78);
const roofMG=arm('NSVT 12.7','hmg',66,5,2.4,.73,.61,.5);
const autocannon=arm('2A72 30mm','auto',85,8,2,.8,.8);
const howitzer=(name,id)=>{const t=catalog[id];return arm(name,'shell',t.range,t.power,7.5*t.reload,null,null,3,60)};
const loadouts=[
 [rifle74,arm('RPG-7 火箭','rocket',38,18,5,.67,.51,2)],
 [arm('2A42 30mm','auto',90,13,1.8,.82,.82),arm('9M113 ATGM','missile',110,23,7.2,.8,.32,3,22),coax],
 [arm('2A46 125mm','cannon',120,20,2.4,.86,.76,2),coax,roofMG],
 [kpvt(50),coax],
 [howitzer('2A33 152mm',4),arm('PKT 自卫','mg',38,4,1.8,.7,.58,.5)],
 [],
 [arm('RPK-74 机枪','mg',76,14,1.4,.79,.62),guard74],
 [arm('9M111 ATGM','missile',115,32,4.6,.81,.32,3,18),guard74],
 [kpvt(73),coax],
 [arm('2A70 100mm','cannon',102,16,3,.82,.78,2),autocannon,coax],
 [arm('2A20 115mm','cannon',101,18,2.6,.83,.69,2),coax],
 [arm('2A46M 125mm','cannon',130,22,2.2,.88,.89,2),coax,roofMG],
 [arm('2A28 73mm','light',65,14,2.4,.75,.67),coax],
 [arm('D-56 76mm','light',85,17,2.6,.78,.69),coax],
 [howitzer('2A31 122mm',14)],
 [howitzer('2A44 203mm',15)],
 [],[]
];
for(const t of catalog){
 t.weapons=loadouts[t.id];
 t.directRange=Math.max(0,...t.weapons.filter(w=>!w.indirect).map(w=>w.range));
 t.range=Math.max(0,...t.weapons.map(w=>w.range))
}
const directGrid=proximityGrid(Math.max(...loadouts.flat().filter(w=>!w.indirect).map(w=>w.range)));
function makeSlots(type,seed){
 return type.weapons.map((spec,i)=>({spec,cd:(seed+i*.37)%1,target:null,score:0}))
}
function reaches(w,k,d){return !w.indirect&&w.vs[k]>0&&d>=w.min&&d<=w.range}
function answerDelay(u,v){
 let best=Infinity,d=D(u,v);
 for(const slot of u.weapons)if(slot.spec.cost<=u.ammo&&reaches(slot.spec,v.k,d))best=Math.min(best,slot.cd);
 return best
}
function acquireWeapons(u,eng){
 const slots=u.weapons,reply=u.response?.kind==='return'?u.response.source:null;
 let masked=null;
 // One neighbourhood and at most one LOS check per candidate across all mounts.
 for(const t of directGrid.near(u)){
  if(!t.spotted||t.hp<=0||abs(t.x-u.x)>u.type.directRange||abs(t.y-u.y)>u.type.directRange)continue;
  const d=D(t,u);
  if(d>u.type.directRange)continue;
  let clearLine;
  for(const slot of slots){
   const w=slot.spec;
   if(!reaches(w,t.k,d)||u.ammo<w.cost)continue;
   const score=(t===reply?10:0)+w.vs[t.k]*(1-.55*d/w.range)*(t.k===5?.66:1);
   if(score<=slot.score)continue;
   if(clearLine===undefined)clearLine=validFire(u,t);
   if(!clearLine){masked=t;break}
   slot.score=score;slot.target=t
  }
 }
 for(const slot of slots)if(slot.target){
  const t=slot.target;t.g.contact=true;
  if(!u.target){u.target=t;u.fireMark=null;u.g.contact=true;eng[nearestLane(t)]++}
 }
 if(!u.target&&masked&&combat(u))seekFireLane(u,masked)
}
function discharge(u,slot,v,side){
 const w=slot.spec;
 if(slot.cd>1e-8||!v||v.hp<=0||u.ammo<w.cost)return;
 const aim=aimVolley(u,v,w),power=volleyPower(u,w);
 if(!w.indirect&&!aim.miss)applyHit(v,power,u.k,w.vs,u);
 if(u.response?.kind==='return'&&v===u.response.source)u.response.until=Math.min(u.response.until,sim.t+.4);
 slot.target=v;
 slot.cd=w.indirect?artilleryReload(side.budget)*u.type.reload:w.cycle;
 u.ammo-=w.cost;
 if(w.indirect){side.spent+=w.cost;u.g.nextGunTick=sim.ticks+3;u.target=v}
 fireVolley(u,v,aim,power,w)
}
function weaponLine(w){
 return w.name+'　'+(w.min?w.min*10+'–':'')+w.range*10+'m　威力 '+w.damage+'　'+(+w.cycle.toFixed(2))+'s'+(w.indirect?' 满频':'　命中 '+Math.round(w.accuracy*100)+'%')+'　耗弹 '+w.cost
}
function slotReadout(g){
 const node=$('slotReadout');if(!node)return;
 let rows=new Map(),ready=0,total=0;
 for(const u of g.units)for(const {spec:w,cd} of u.weapons){
  if(!rows.has(w))rows.set(w,{n:0,r:0,next:Infinity});
  const a=rows.get(w);a.n++;total++;
  if(u.ammo<w.cost)continue;
  if(cd<=1e-8){ready++;a.r++}else a.next=Math.min(a.next,cd)
 }
 node.hidden=!total;
 const label='武器就绪　'+ready+' / '+total+'　详情';
 if(node.textContent!==label)node.textContent=label;
 const hint=Array.from(rows,([w,a])=>w.name+'　'+a.r+'/'+a.n+(isFinite(a.next)?'　下次装填完成 '+a.next.toFixed(1)+'s':a.r<a.n?'　缺弹':'')).join('\n');
 if(node.title!==hint)node.title=hint
}
