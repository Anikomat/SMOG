const deckModels=[0,1,2,3,4,5];
function refreshDeck(){
 $('cards').innerHTML=deckModels.map((m,k)=>{
  const t=catalog[m];
  return '<div class="modelCard"><select aria-label="'+spec[k][0]+'型号" data-class="'+k+'">'+classes[k].map(item=>'<option value="'+item.id+'" '+(m===item.id?'selected':'')+'>'+item.name+'</option>').join('')+'</select><button class="card" draggable="true" data-k="'+k+'" data-model="'+m+'"><div class="plate">'+modelCard(m)+'</div><div class="title"><span>'+t.role+'</span><b>'+cash(t.price)+'</b></div></button></div>'
 }).join('');
 for(let s of $('cards').querySelectorAll('select')){
  s.onchange=()=>{deckModels[+s.dataset.class]=+s.value;refreshDeck()};
  s.onkeydown=e=>e.stopPropagation()
 }
 for(let b of $('cards').querySelectorAll('.card')){
  const m=+b.dataset.model;
  b.title=describeModel(catalog[m])+'\n点击增编，或拖至底部群牌';
  b.onclick=()=>add(m,focus());
  b.ondragstart=e=>{dragK=m;e.dataTransfer.setData('text/plain',String(m));b.classList.add('drag')};
  b.ondragend=()=>{dragK=-1;b.classList.remove('drag');document.querySelectorAll('.over').forEach(n=>n.classList.remove('over'))}
 }
}
$('cards').insertAdjacentHTML('afterend','<button id="workshopBtn">编制工坊　＋</button>');
$('workshopBtn').onclick=openWorkshop;
const saveKey='river-front.custom.v1';
let savedKits=[];
try{
 const data=JSON.parse(localStorage.getItem(saveKey)||'[]');
 if(Array.isArray(data))savedKits=data.filter(f=>typeof f?.name==='string'&&Array.isArray(f.kinds)&&f.kinds.length&&f.kinds.every(m=>Number.isInteger(m)&&!!catalog[m]))
}catch{}
function storeKits(){
 try{localStorage.setItem(saveKey,JSON.stringify(savedKits));return true}catch{return false}
}
function openWorkshop(){
 const target=focus();
 const rows=classes.map((types,k)=>'<div class="modelLine"><div class="family">'+spec[k][0]+'</div>'+types.map(t=>'<div class="loadout" data-item="'+t.id+'">'+modelCard(t.id)+'<div><strong>'+t.name+'</strong><em>'+cash(t.price)+'</em></div><small>'+t.role+' · '+(t.range?t.range*10+' m':'载量 '+t.cargo)+'</small><div class="amount"><button data-change="-1">−</button><input type="number" min="0" step="1" aria-label="'+t.name+' 数量" value="0"><button data-change="1">＋</button></div></div>').join('')+'</div>').join('');
 modal('编制工坊','<div id="workshop"><div class="kitShelf"><div class="row"><b>预设编制</b><button id="emptyKit">清空</button></div><div id="library"></div><button id="copyKit">复制主选群编制</button></div><div class="kitGrid">'+rows+'</div><div class="kitSummary"><strong>编制预览</strong><div id="estimate"></div><div id="explain"></div><input id="kitName" placeholder="模板名" maxlength="12"><div class="saveRow"><button id="saveKit">保存副本</button><button id="deleteKit">删除</button></div><div id="kitMsg"></div><button id="applyKit"></button><button id="raiseKit" class="gold"></button></div></div>');
 let selected=0,all=[],draft=modelCounts();
 const fields=[...$('workshop').querySelectorAll('[data-item]')];
 const msg=text=>$('kitMsg').textContent=text;
 function redraw(){
  let cost=0,missing=0,count=0,org=0,den=0,scouts=0,active=0,guns=0,log=0;
  const paid=fieldCounts(target);
  for(const t of catalog){
   let n=draft[t.id];count+=n;cost+=n*t.price;missing+=Math.max(0,n-Math.max(target.roster[t.id],paid[t.id]))*t.price;
   if(n){scouts=Math.max(scouts,t.sight);if(t.org){org+=n*t.org;den+=n}if(t.k<4)active+=n;else if(t.k===4)guns+=n;else log+=n}
  }
  const funds=floor(sim.sides[0].money);
  $('estimate').innerHTML=[['总数',count],['直射 / 炮 / 补',active+' / '+guns+' / '+log],['组织上限',den?2*round(org/(2*den)):'—'],['最远视野',scouts*10+' m'],['资金',cash(funds)],['整编总价',cash(cost)]].map(([s,v])=>'<div><span>'+s+'</span><b>'+v+'</b></div>').join('');
  $('applyKit').textContent='补入 '+pad(target.id+1)+' 群　'+cash(missing);
  $('applyKit').title='仅按型号补足缺额，保留已有装备和队列';
  $('applyKit').disabled=!missing||target.cut||target.destroyed||missing>funds;
  $('raiseKit').textContent='新建战斗群　'+cash(cost);
  $('raiseKit').disabled=!count||cost>funds;
  $('deleteKit').disabled=selected<formations.length;
  $('saveKit').disabled=!count||count>4096;
  $('saveKit').textContent=selected>=formations.length?'更新模板':'保存副本';
  for(const el of fields){
   const n=draft[+el.dataset.item];el.classList.toggle('loaded',!!n);
   if(document.activeElement!==el.querySelector('input'))el.querySelector('input').value=n;
   el.querySelector('button').disabled=!n
  }
  if(!count)msg('选择型号并设置小组数量');
  else if(cost>funds)msg('新建还差 '+cash(cost-funds));
  else if(!active)msg('无直射力量，需友军掩护');
  else if(!log)msg('未配补给，注意续航');
  else msg('补入只增加缺额，现役保留')
 }
 function describe(t){
  $('explain').innerHTML='<strong>'+t.name+'　'+t.role+'</strong><p>'+t.note+'</p><div>生命 '+t.hp+'　组织 '+t.org+'<br>速度 '+t.speed+'　视野 '+t.sight*10+' m<br>'+(t.range?t.weapons.map(w=>w.name+' '+(w.min?w.min*10+'–':'')+w.range*10+'m / '+(+w.cycle.toFixed(2))+'s'+(w.indirect?' 满频':'')).join('<br>'):'载量 '+t.cargo)+'　'+(canSwim(t.k)?'可泅渡':'陆路')+'</div>'
 }
 function load(i){
  selected=i;all=formations.concat(savedKits);
  draft=i===-2?target.roster.slice():i<0?modelCounts():modelTally(all[i].kinds);
  $('kitName').value=i<0?'':all[i].name;
  $('library').replaceChildren();
  all.forEach((f,j)=>{
   const b=document.createElement('button');b.classList.toggle('on',i===j);
   b.textContent=(j>=formations.length?'★ ':'')+f.name;
   b.title=kitSummary(f.kinds)+' · '+cash(costOf(f.kinds));b.onclick=()=>load(j);$('library').append(b)
  });
  describe(catalog[draft.findIndex(Boolean)]||catalog[0]);redraw()
 }
 for(const el of fields){
  const m=+el.dataset.item,t=catalog[m],field=el.querySelector('input');
  el.onmouseenter=el.onfocusin=()=>describe(t);
  field.oninput=()=>{draft[m]=clamp(floor(+field.value||0),0,4096);redraw()};
  field.onblur=()=>field.value=draft[m];
  for(const btn of el.querySelectorAll('button'))btn.onclick=()=>{draft[m]=clamp(draft[m]+Number(btn.dataset.change),0,4096);redraw()}
 }
 $('emptyKit').onclick=()=>load(-1);$('copyKit').onclick=()=>load(-2);
 $('saveKit').onclick=()=>{
  const name=$('kitName').value.trim();if(!name)return msg('请填写模板名');
  let idx=savedKits.findIndex(f=>f.name===name);
  if(idx>=0&&idx!==selected-formations.length)return msg('同名模板已存在');
  if(idx<0)idx=savedKits.length;
  savedKits[idx]={name,kinds:modelList(draft)};
  load(idx+formations.length);msg(storeKits()?'已保存到此浏览器':'已保存至当前页面，浏览器禁止持久化')
 };
 $('deleteKit').onclick=()=>{
  if(selected<formations.length)return;
  savedKits.splice(selected-formations.length,1);load(0);msg(storeKits()?'已删除自定义模板':'仅在本页删除')
 };
 function purchase(fresh){
  const kinds=modelList(draft),list=fresh?kinds:deficit(target,kinds);
  if(!list.length||costOf(list)>sim.sides[0].money||!fresh&&(target.cut||target.destroyed))return;
  takeCommand();const vacant=target.forming&&!target.destroyed&&target.task==='idle'&&!sumCounts(target.goal)&&!target.units.length&&!target.queue.length;
  const g=fresh&&!vacant?openGroup(0):target;
  const empty=!sumCounts(g.goal);
  if(empty){
   const name=($('kitName').value.trim()||'自编').replace(/[<>&"']/g,'').slice(0,10);
   g.name=name+' '+pad(g.id+1);g.icon=formations[selected]?.icon??catalog[list[0]].k
  }
  for(const id of list)buy(g,id,true);
  if(g.forming)g.template=-2;
  closeBox();choose(g.id);switchTab('groups');report(g.name+' · 编入 '+list.length+' 组');toast('已加入部署队列 · '+cash(costOf(list)))
 }
 $('applyKit').onclick=()=>purchase(false);$('raiseKit').onclick=()=>purchase(true);
 load(0)
}
$('info29').insertAdjacentHTML('afterend','<div id="width35" hidden>穿插队形　'+[1,2,3].map(n=>'<button data-width="'+n+'" class="'+(n===columnWidth?'on':'')+'">'+columnName[n]+'</button>').join('')+'</div>');
for(let btn of $('width35').querySelectorAll('button'))btn.onclick=()=>{
 columnWidth=+btn.dataset.width;
 for(let b of $('width35').querySelectorAll('button'))b.classList.toggle('on',b===btn)
}
