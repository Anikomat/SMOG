// Interaction study only. No simulation orders leave this offline page.
let selectedGroup=0,commandModes=[1,0,3],showStock=false,targets=[]
const orders=['移动','推进','穿插','停止','撤退']
const groupData=[
 ['机械化',92,32,44,'advance'],['装甲',78,42,58,'run'],['火力',61,23,67,'flank']
]
function openField(){
 selectedGroup=0;commandModes=[1,0,3];showStock=false;targets=[[53,38],[62,49],null]
 jump('field')
}
function battle(){
 const m=maps[saved.map],ids=saved.kits[saved.active]
 const scene=saved.map===7?'<img class="orbital" src="'+battlePhoto+'" alt="">':'<canvas class="orbital" id="paperMap" width="900" height="900"></canvas>'
 const stampAt=(x,y)=>'left:'+x+'%;top:'+y+'%'
 const controls=orders.map((n,i)=>`<button data-a="order" data-v="${i}" class="${commandModes[selectedGroup]===i?'on':''}">${stamp(field.symbols[['move','advance','flank','idle','retreat'][i]])}${n}<kbd>${'MADSR'[i]}</kbd></button>`).join('')
 const deck=ids.map(i=>{
  const k=i%3*24+Math.floor(i/3)
  const im=i>=72?'<span class="chip jet">'+ico('jet')+'</span>':'<span class="chip" style="background-position:'+(k%6)*20+'% '+Math.floor(k/6)*100/11+'%"></span>'
  return `<div title="${units[i][1]}">${im}<b>${units[i][0]}</b><small>$${units[i][2]}</small></div>`
 }).join('')
 return `<section class="battle">
 <div class="terrain">${scene}<svg viewBox="0 0 1600 900" preserveAspectRatio="none" width="100%" height="100%">
 <defs><marker id="tip" markerWidth="7" markerHeight="7" refX="5" refY="3" orient="auto"><path d="M0 0L6 3L0 6Z" fill="#ffcc5d"/></marker></defs>
 ${targets.map((p,i)=>p?`<path d="M${groupData[i][2]*16} ${groupData[i][3]*9} L${p[0]*16} ${p[1]*9}" stroke="#ffce64" stroke-width="3" marker-end="url(#tip)" stroke-dasharray="12 5" opacity="${selectedGroup===i?1:.56}"/>`:'').join('')}</svg>
 <span class="sectorMark" style="${stampAt(54,36)}">E</span>
 <span class="sectorMark foeMark" style="${stampAt(73,54)}">H</span>
 ${groupData.map(([n,h,x,y,s],i)=>`<button class="marker ${selectedGroup===i?'on':''}" style="${stampAt(x,y)}" data-a="group" data-v="${i}">${stamp(field.symbols[s])} ${n2(i+1)}</button>`).join('')}</div>
 <div class="tbar"><button data-a="back">${ico('back')} 返回</button><b>${m.name}　/　指挥预览</b><span class="timeRead">Ⅱ　00:00:00</span>
 <div class="scores"><span>0</span><i></i> ${saved.map===1?600:1000} <i></i><span>0</span></div>
 <strong>DEFCON　5</strong><b class="funds">$ ${saved.money}</b><button data-a="stock" class="${showStock?'on':''}">出战卡组　${ids.length}　${showStock?'−':'+'}</button></div>
 <div class="locator"><canvas id="plot" width="182" height="182"></canvas>${pins(m)}</div>
 <div class="toolbar">
 <div class="groups">${groupData.map(([n,h,x,y,s],i)=>`<button data-a="group" data-v="${i}" class="${selectedGroup===i?'on':''}"><b>${n2(i+1)}　${n}群</b><span>组织度 ${h}%</span><i style="--org:${h}%"></i></button>`).join('')}</div>
 <div class="commands">${controls}</div></div>
 <div class="help">1–3　切换战斗群<br>单击地图　预画路线</div>
 ${showStock?`<aside class="activeList"><h2>${presets[saved.active][0]} <small>${ids.length}/18</small></h2><div>${deck}</div></aside>`:''}
 </section>`
}
function fieldAction(a,v){
 if(a==='group')selectedGroup=v
 else if(a==='order'){commandModes[selectedGroup]=v;if(v===3)targets[selectedGroup]=null}
 else if(a==='stock')showStock=!showStock
 else return false
 paint();return true
}
function fieldKey(e){
 const k=e.key.toUpperCase()
 if(k.length!==1)return
 if('123'.includes(k))return fieldAction('group',+k-1)
 if('MADSR'.includes(k))return fieldAction('order','MADSR'.indexOf(k))
}
function markPlan(e){
 const el=e.target.closest('.terrain')
 if(!el||e.target.closest('button'))return
 const rect=el.getBoundingClientRect()
 if(commandModes[selectedGroup]===3)commandModes[selectedGroup]=0
 targets[selectedGroup]=[(e.clientX-rect.left)/rect.width*100,(e.clientY-rect.top)/rect.height*100]
 paint()
}
function radar(){
 traceMap(maps[saved.map])
 const big=document.querySelector('#paperMap')
 if(big)big.getContext('2d').drawImage(document.querySelector('#plot'),0,0,big.width,big.height)
}
