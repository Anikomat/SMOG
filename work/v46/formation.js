// A new formation uses exactly the same wallet and deployment queue as a card.

const formations=[
 {name:'步兵',icon:0,kinds:[0,0,0,0,0,0,0,1,3,5]},
 {name:'机步',icon:1,kinds:[0,0,1,1,1,1,1,2,3,5]},
 {name:'装甲',icon:2,kinds:[1,1,1,1,2,2,2,2,3,5]}
].map(f=>({...f,kinds:f.kinds.concat(f.kinds)}));
for(let [name,icon,half] of [
 ['反装甲',0,[0,0,0,7,7,7,6,8,12,5]],
 ['城镇突击',0,[0,0,0,6,6,9,9,10,3,16]],
 ['快速侦察',3,[8,8,8,8,0,12,13,3,3,17]],
 ['重装突破',2,[9,9,9,1,11,11,2,2,12,16]],
 ['炮兵支援',4,[0,6,8,12,12,14,4,15,17,5]],
 ['预备步兵',0,[0,0,0,0,0,0,0,6,3,5]]
])formations.push({name,icon,kinds:half.concat(half)})
function kitSummary(ks){
 return catalog.map((r,k)=>{let n=ks.filter(v=>v===k).length;return n?r.name+'×'+n:''}).filter(Boolean).join('　')
}
function templateIndex(g){
 return g.template>=0?g.template:g.goal[2]?2:g.goal[1]?1:0
}
function missingKit(g){
 if(g.template===-2||g.template===undefined)return [];
 const idx=templateIndex(g);
 let missing=complement(g,idx),count=0;
 for(let k=0;k<4;k++)count+=Math.max(g.goal[k],counts(g,k));
 const required=formations[idx].kinds.filter(m=>catalog[m].k<4).length;
 return missing.filter(m=>catalog[m].k<4).slice(0,Math.max(0,required-count)).concat(missing.filter(m=>catalog[m].k===5).slice(0,Math.max(0,2-g.goal[5])))
}
function rejoinStrength(g){
 let goal=sumCounts(g.goal.slice(0,4));
 return Math.min(goal,Math.max(3,Math.ceil(goal*((g.s||sim.pilot)?.45:.6))))
}
const sumCounts=a=>a.reduce((n,k)=>n+k,0);
function openGroup(s){
 let a=sim.sides[s],b=a.entries[[1,0,2][a.groups.length%3]];
 let g=makeGroup(s,'新编第 '+(a.groups.length+1)+' 群',[],b.x,b.y,0);
 g.forming=true;g.template=-1;
 // Last-known enemy positions must be earned by spotting the new unit.
 if(s){g.visible=false;g.seen=-100}
 return g
}
function deficit(g,kinds){
 const need=modelTally(kinds),paid=fieldCounts(g);
 return kinds.filter(m=>need[m]-- > Math.max(g.roster[m],paid[m]))
}
function complement(g,idx){return deficit(g,formations[idx].kinds)}
const costOf=ks=>ks.reduce((v,m)=>v+catalog[m].price,0);
function purchaseList(g,idx,ks){
 if(!ks.length||g.cut||sim.sides[g.s].money<costOf(ks))return false;
 let fresh=!sumCounts(g.goal)&&!g.units.length;
 for(let k of ks)buy(g,k,true);
 if(fresh){
 g.icon=formations[idx].icon;
 g.name=formations[idx].name+'增援群 '+pad(g.id+1)
 }
 g.template=idx;
 return true
}
function chooseFront(s){
 let side=sim.sides[s],ranks=objectives.map(b=>{
 if(b.home!=null&&(b.home!==s||b.owner===s&&!b.contested))return -Infinity;
 let friends=0,enemy=0;
 for(let g of side.groups)if(!g.aiOrder&&!g.routed&&g.task!=='retreat'&&g.lane===b.id&&g.task!=='idle')
 friends+=g.units.filter(combat).length*(D(g,b)<170?1:.48)*orgPoints(g)/200;
 for(let g of sim.sides[1-s].groups)if(g.units.some(u=>combat(u)&&u.spotted&&D(u,b)<125))enemy+=1;
 return (b.home===s?22:0)+(b.owner===1-s?18:b.owner===-1?12:0)+(b.contested?8:0)+Math.min(enemy,6)*1.4-friends-D(b,bases[s])/N*2
 });
 return ranks.indexOf(Math.max(...ranks))
}
function assembled(g){
 let live=g.units.filter(combat).length;
 if(!g.forming)return live>=Math.max(1,rejoinStrength(g));
 return live>0&&!g.queue.length&&!missingKit(g).length&&
  live>=Math.min(18,sumCounts(g.goal.slice(0,4)))&&(!g.goal[5]||g.units.some(u=>u.k===5))
}
function holdForAssembly(g){
 if(!g.forming||g.task==='idle'||g.task==='retreat'||g.routed)return false;
 // Keep a player's pre-drawn lines while the new force forms at home.
 if(!g.units.every(nearEntry)){g.forming=false;return false}
 if(!(g.s||sim.pilot))return false;
 if(!assembled(g))return true;
 g.forming=false;g.waiting=false;
 for(let u of g.units){u.spawn=false;u.path=[];u.dest=null}
 if(g.plan)assignRoles(g,true);
 if(!g.s)report('AI · '+g.name+' 集结完成，执行原命令');
 return false
}
function dispatchFormation(g){
 if(g.destroyed||g.task!=='idle'||g.routed||g.cut||g.waiting||g.contact)return;
 // Form up at the entry. A spent group that has rallied can also be re-tasked.
 if(!assembled(g))return;
 let lane=chooseFront(g.s);
 for(let u of g.units)u.spawn=false;
 // Commit the first ready group to a scoring objective before assigning wings.
 if(sim.sides[g.s].groups.some(f=>f.autoFront&&!f.routed&&!f.destroyed&&f.units.some(combat))&&sendSector(g)){g.forming=false;return}
 if(command(g,'advance',[objectives[lane]])===false)return;
 g.forming=false;
 if(!g.s)report('AI · '+g.name+' 支援 '+keys[lane]+' · '+sectorLabel(g))
}
function buildForces(s){
 let a=sim.sides[s],custom=a.groups.filter(g=>g.template!==undefined);
 reinforceFront(s);
 for(let g of custom)dispatchFormation(g);
 const empty=custom.filter(g=>g.forming&&g.template===-1&&!g.destroyed&&!g.routed&&!g.cut&&!g.units.length&&!g.queue.length&&!sumCounts(g.goal));
 let pending=custom.filter(g=>!empty.includes(g)&&g.forming&&!g.routed&&!g.cut&&!g.contact&&g.task!=='retreat'&&g.units.every(nearEntry));
 // Respect paid orders, even if the player has built a non-standard force.
 for(let g of pending){
 let slots=[],idx=templateIndex(g);
 for(let k of missingKit(g)){
 if(costOf(slots)+catalog[k].price>a.money)continue;
 slots.push(k)
 }
 if(purchaseList(g,idx,slots)&&!s)report('AI · '+g.name+' 加入队列 '+slots.length+' 组');
 }
 // Each group has its own deployment queue. Only start fully funded groups.
 const minimum=Math.min(...formations.map(f=>costOf(f.kinds)));
 if(a.money<minimum)return;
 const armor=sim.sides[1-s].groups.some(g=>g.units.some(u=>u.spotted&&u.k===2));
 while(a.money>=minimum){
 let idx=drawFormation(a,armor);
 if(idx===undefined)break;
 let types=formations[idx].kinds;
 let fresh=empty.shift()||openGroup(s);
 if(!purchaseList(fresh,idx,types))break;
 
 if(!s)report('AI · 组建'+fresh.name+'，投入 '+cash(costOf(types)))
 }
}
function quickBuild(g,idx){
 let slots=complement(g,idx),price=costOf(slots);
 if(!slots.length)return toast('该编制已满足');
 if(g.cut)return toast('断补期间无法增编');
 if(sim.sides[0].money<price)return toast('还需 '+cash(Math.ceil(price-sim.sides[0].money)));
 takeCommand();
 if(purchaseList(g,idx,slots)){
 report(g.name+' · 已排入 '+slots.length+' 组，消耗 '+cash(price));toast('按队列部署，完成后可下达命令');
 signature='';hud();dirty=true
 }
}
function formationTools(g){
 if(!g.forming||g.task==='retreat')return '';
 if(g.template!==-1)return '';
 return '<div class="kit"><small>'+(sim.pilot?'AI 正在编组 · 手选将接管':'快速编组 · 标准 20 组，仅补缺额')+'</small><div>'+formations.slice(0,3).map((f,i)=>{
 let ks=complement(g,i),cost=costOf(ks);
 let hint=kitSummary(ks)+'　标准组织度 '+orgAverage(f.kinds);
 return '<button class="lite" data-kit="'+i+'" title="补入'+hint+'，需 '+cash(cost)+'" '+(!ks.length||g.cut?'disabled':'')+'>'+f.name+' <b>'+cash(cost)+'</b></button>'
 }).join('')+'</div><div class="kitInfo">悬停查看搭配 · 右栏可打开编制工坊</div></div>'
}
function updateKit(g){
 let el=$('detail').querySelector('.kit');if(!el)return;
 let buttons=el.querySelectorAll('[data-kit]');
 let info=el.querySelector('.kitInfo');
 for(let btn of buttons){
 btn.classList.toggle('short',sim.sides[0].money<costOf(complement(g,+btn.dataset.kit)));
 btn.onmouseenter=btn.onfocus=()=>info.textContent=kitSummary(complement(g,+btn.dataset.kit))+' · 标准组织度 '+orgAverage(formations[+btn.dataset.kit].kinds);
 btn.onmouseleave=btn.onblur=()=>info.textContent='悬停查看兵种搭配'
 }
}

