const glyphBits={
 contour:'3c42bda5a9b1423c',eye:'003c429999423c00',flag:'fefffffe80808080',trophy:'7effdb7e3c18187e',
 help:'7ec3c3060c180018',reset:'1ec3c1e1f081423c',play:'80e0f8fefef8e080',pause:'6666666666666666',
 fire:'0818185a7ef7e766',army:'ffc3a59999a5c3ff',aim:'183c5ae7e75a3c18',layers:'183c7eff66bd663c',
 hex:'183c66c3c3663c18',plus:'001818ffff181800',minus:'000000ffff000000',fit:'e7818100008181e7',
 move:'80e0f8fef0d8880c',flank:'0406fffe84bc9090',advance:'183c66c3183c66c3',retreat:'003366cccc663300',
 idle:'007e7e7e7e7e7e00',undo:'10307efe7303033e',expand:'e7c3a50000a5c3e7',
 coin:'3c7edbffffdb7e3c',crate:'ffc3a59999a5c3ff',mount:'081c3e6bd980ffff'
};
function bitIcon(rows,width,unit){
 let d='';
 rows.forEach((row,y)=>{for(let x=0;x<width;x++)if(row&(1<<(width-1-x)))d+='M'+x*unit+' '+y*unit+'h'+unit+'v'+unit+'h-'+unit+'z'});
 return '<svg aria-hidden="true" width="'+width*unit+'" height="'+rows.length*unit+'" shape-rendering="crispEdges" fill="currentColor"><path d="'+d+'"/></svg>'
}
const glyphCache={};
function ico(id){return glyphCache[id]??=bitIcon((glyphBits[id]||glyphBits.fit).match(/../g).map(n=>parseInt(n,16)),8,2)}
document.querySelectorAll('[data-i]').forEach(e=>e.innerHTML=ico(e.dataset.i));
$('expand').innerHTML=ico('expand');
const troopBits=Array.from({length:6},(_,k)=>{
 const ring=[0,0,0x1f0,0x208,0x404,0x208,0x1f0,0,0];
 return Array.from({length:9},(_,y)=>{
 let a=round(y*1.5),r=y===0||y===8?8191:4097;
 if(k<2)r|=(y%2?3<<(a-1):1<<a);
 if(k<2||k===3)r|=(y%2?3:1)<<(12-a);
 if(k===1||k===2)r|=ring[y];
 if(k===4)r|=[0,0,0,224,224,224,0,0,0][y];
 if(k===5)r|=y===4?8191:64;
 return r
 })
});
const troopIcons=troopBits.map(rows=>bitIcon(rows,13,2));
function sym(k){return troopIcons[k]}
let tool='move',toastTimer,prevPause=true,dirty=true,signature='',lastRow='',zoom=1,pan=P(0,0),show={clean:false,contour:false,control:false,grid:false};
function toast(t){$('notify').textContent=t;$('notify').hidden=false;clearTimeout(toastTimer);toastTimer=setTimeout(()=>$('notify').hidden=true,2200)}
function choose(i,multi=false){if(battleView)leaveBattle();if(show.clean)$('clean').click();
 if(multi&&sel.includes(i)&&sel.length>1)sel=sel.filter(j=>j!==i);
 else sel=multi?[i,...sel.filter(j=>j!==i)]:[i];
 switchTab($('roster').hidden?false:'groups');dirty=true;hud()
}
function selectTool(m){if(battleView)leaveBattle();if(show.clean)$('clean').click();
 if(m==='undo'){undoOrder();return}
 if(m!=='move'&&chosen().every(g=>g.routed))return orgLockMessage();
 if(m==='idle'&&chosen().every(groupLocked)){toast('接敌中可换令或撤退');return}
 if(m==='retreat'||m==='idle'){give(m,m==='retreat'?[bases[0]]:[]);return}
 tool=m;$('width35').hidden=m!=='flank';$('info29').hidden=m==='flank';document.querySelectorAll('[data-tool]').forEach(b=>b.classList.toggle('on',b.dataset.tool===tool));
 $('world').style.cursor=tool==='move'?'default':'crosshair';
 $('hint').hidden=tool==='move';$('hint').textContent=(m==='flank'?'从入口拖至出口 · 整群沿箭头行军':'拖出目标阵线 · 到线展开')+' · 替换当前命令 · Esc 取消'
}
function give(m,line){
 if(m==='flank'&&(line.length<2||polyLength(line)<3))return toast('请拖绘有方向的路线');
 if(chosen().every(g=>g.routed))return orgLockMessage();
 let gs=chosen().filter(g=>!g.destroyed&&!g.routed&&(isLine(m)?g.task!=='retreat':!groupLocked(g)||m==='retreat'));
 if(!gs.length){toast('当前不能整群改位 · 接敌时仍可用 A / D 画线，撤退中请等待');return}
 if(m==='advance'&&line.length>1&&gs.length>1){
  let dx=line.at(-1).x-line[0].x,dy=line.at(-1).y-line[0].y;
  gs.sort((a,b)=>(a.x-b.x)*dx+(a.y-b.y)*dy)
 }
 record(gs,m);
 gs.forEach((g,i)=>{
 let sub=line;if(m==='advance'&&line.length>1&&gs.length>1)sub=Array.from({length:11},(_,j)=>linePoint(line,(i+j/10)/gs.length));
 if(isLine(m))lineOrder(g,m,sub);else command(g,m,sub)
 });
 report(gs.map(g=>pad(g.id+1)).join(' / ')+' 群 · '+modeName[m]+'指令');if(gs.length<sel.length)toast('已跳过受限的群');else if(isLine(m))toast(m==='advance'?'整群推进至阵线':'整群'+columnName[columnWidth]+'行军 · 按箭头顺序穿插');
 selectTool('move');dirty=true;hud()
}
function add(k,g){
 if(g.destroyed)return toast("该群已全歼，请新建群");
 if(g.cut)return toast('群已断补，恢复连接后才能增援');
 if(!buy(g,k,true))return toast('资金不足或暂时无法增援');
 takeCommand();if(g.goal.reduce((a,b)=>a+b,0)===1)g.icon=catalog[k].k;
 report(g.name+' · 增编'+catalog[k].name);toast(catalog[k].name+' 已加入'+g.name+'的部署队列');choose(g.id)
}

let dragK=-1;
$('orders').innerHTML=[['move','移动','M'],['advance','推进','A'],['flank','穿插','D'],['idle','停止','S'],['retreat','撤退','R'],['undo','','Z']].map(([m,t,k])=>'<button class="'+(m==='retreat'?'ret':'')+'" data-tool="'+m+'" title="'+(t||'撤销')+'  '+k+'">'+ico(m)+t+((k==='A'||k==='D')?'<kbd>'+k+'</kbd>':'')+'</button>').join('');
$('orders').onclick=e=>{let b=e.target.closest('button');if(b)selectTool(b.dataset.tool)};
const side29=document.querySelector('aside'),map29=$('map');
side29.prepend($('mini'));side29.querySelector('.economy').after($('cards'));
map29.insertAdjacentHTML('beforeend','<div id="cmd29"><div id="info29"></div></div><div id="strip29"></div>');
$('cmd29').append($('orders'));$('strip29').append($('rows'),$('create'));
$('rows').onwheel=e=>{e.preventDefault();$('rows').scrollLeft+=e.deltaY||e.deltaX};
$('create').title='新建群';$('create').textContent='＋';
function switchTab(f){
 document.body.classList.toggle('panel29',!!f);$('fires').hidden=f!==true;$('roster').hidden=f!=='groups';
 $('fireBtn').classList.toggle('on',f===true);$('rosterBtn').classList.toggle('on',f==='groups');if(f===true)fireUI()
}
switchTab(false);
$('fireBtn').onclick=()=>switchTab($('fires').hidden);$('rosterBtn').onclick=()=>switchTab($('roster').hidden?'groups':false);
$('create').onclick=()=>{
 let g=openGroup(0);
 choose(g.id);switchTab('groups');$('rows').children[g.id].scrollIntoView({block:'nearest'});
 toast(sim.pilot?'已保留托管，AI 将优先填充新群':'选择快速编组，或点击右侧单位卡')
};
function status(g){if(g.destroyed)return "被围全歼";if(g.forming&&!g.routed&&(g.task==='idle'||sim.pilot&&g.task!=='retreat')){if(g.queue.length)return '集结 '+g.queue.length+' 组';if(!sumCounts(g.goal))return sim.pilot?'待编组':'空群';if(!g.s&&sim.pilot&&missingKit(g).length)return '待增编'}return g.routed?orgState(g):g.cut?'断补':g.task==='retreat'?'撤退':g.plan?(g.aiOrder?.kind==='fill'?'填线':g.aiOrder?.kind==='hold'?'出口展开':planSummary(g)):groupLocked(g)?(g.contact?'交战':'脱离中'):!g.units.length?'整备':g.waiting?'集结':g.sector!=null?keys[g.lane]+' · '+sectorLabel(g):g.units.some(u=>u.path.length&&u.k!==5)||g.line.length&&!sim.t?modeName[g.task]:g.task==='idle'?'待命':'驻守'}
function stat(g,k){let units=g.units.filter(u=>k!=='ammo'||u.k<5);return round(100*units.reduce((s,u)=>s+u[k],0)/(units.reduce((s,u)=>s+(k==='ammo'?100:u.type.hp),0)||1))}
function bar(n,color){return '<span class="bar"><i style="width:'+n+'%;background:'+(n<30?'#f18b72':color||'')+'"></i></span>'}
function setPilot(on){
 if(sim.pilot===on||sim.end)return;
 let a=sim.sides[0];
 if(on){
 a.zone=null;radarKey="";sim.fireBefore=[a.manual,a.budget];a.manual=false;sim.joinPilot=true;
 }else{
 [a.manual,a.budget]=sim.fireBefore;sim.joinPilot=false
 }
 sim.pilot=on;
 let text=on?'蓝方已交给 AI 指挥':'已恢复手动指挥';
 report(text);toast(text+(on&&sim.paused?' · 按空格继续':''));
 dirty=true;
 if(!$('fires').hidden)fireUI();
 hud()
}
function takeCommand(){if(sim.pilot)setPilot(false)}
$('pilot').onclick=()=>setPilot(!sim.pilot);
function hud(){
 openingHUD();
 let btn=$('pilot');
 if(btn.dataset.flag!==String(sim.pilot)){
 btn.dataset.flag=String(sim.pilot);btn.setAttribute('aria-pressed',String(sim.pilot));
 btn.querySelector('span').textContent=sim.pilot?'托管中':'AI 托管';
 btn.title=sim.pilot?'点击或按 P 交还指挥权，手动下令也会结束托管':'AI 托管  P · 自动组建新群、调兵、补员和分配炮火'
 }
 btn.disabled=!!sim.end;
 if(!$('fires').hidden&&sim.pilot){$('budget').value=sim.sides[0].budget;$('freq').textContent=fireRateText(sim.sides[0].budget)}

 if(focus().plan)assignRoles(focus());groupHUD();planStatus();
 let [a,b]=sim.sides;
 $('time').textContent=timeStr(sim.t);$('blue').textContent=a.score;$('red').textContent=b.score;
 $('bs').style.width=Math.min(100,a.score/3)+'%';$('rs').style.width=Math.min(100,b.score/3)+'%';
 let run=sim.paused?(sim.t?'继续推演':'开始推演'):'暂停';
 if(!sim.paused&&sim.pilot&&!$('notify').hidden&&$('notify').textContent.includes('按空格继续'))$('notify').hidden=true;
 if($('run').dataset.r!==run){$('run').innerHTML=ico(sim.paused?'play':'pause',14)+run;$('run').dataset.r=run}
 document.querySelectorAll('[data-speed]').forEach(n=>n.classList.toggle('on',+n.dataset.speed===sim.speed));
 $('balance').textContent=cash(floor(a.money+1e-8));$('rate').textContent='+'+cash(round(income()))+'/min';$('heat').style.width=sim.heat*100+'%';$('level').textContent=['平静','低烈度','中烈度','高烈度'][sim.heat<.025?0:sim.heat<.32?1:sim.heat<.68?2:3]+'  '+round(sim.heat*100)+'%';
 $('summary').textContent=a.groups.length+' 个群  /  '+a.groups.reduce((v,g)=>v+g.units.length,0)+' 个小组';
 if($('rows').children.length!==a.groups.length){
 $('rows').innerHTML=a.groups.map(g=>'<button class="entry" data-g="'+g.id+'" title="点击选择，Shift 多选，双击定位，可拖入增援卡"><span class="sym"></span><span class="grow"></span></button>').join('');
 document.querySelectorAll('.entry').forEach((n,i)=>{
 n.onclick=e=>choose(i,e.shiftKey);n.ondblclick=()=>locate(allied()[i]);
 n.ondragover=e=>{if(dragK>=0){e.preventDefault();n.classList.add('over')}};n.ondragleave=()=>n.classList.remove('over');n.ondrop=e=>{e.preventDefault();n.classList.remove('over');if(dragK>=0)add(dragK,allied()[i])}
 })}
 a.groups.forEach((g,i)=>{
 let n=$('rows').children[i],st=status(g),{present,full:count,ratio}=frontStrength(g),health=stat(g,'hp');
 n.classList.toggle('selected',sel.includes(i));let key=[st,count,present,g.units.length,health,orgText(g),orgValue(g),g.icon,g.name].join();
 if(n.dataset.key===key)return;n.dataset.key=key;
 n.firstChild.innerHTML=sym(g.icon)+'<b>'+pad(i+1)+'</b>';
 n.title=g.name+' · '+st+' · 黄条 到位 '+present+'/'+count+' · 生命 '+health+'% · 绿条 组织度 '+orgText(g)+' · 双击定位，拖入增援';
 n.lastChild.innerHTML='<strong>'+g.name+'</strong><span class="row"><span class="state">'+st+'</span><b>'+g.units.length+'</b></span>'+bar(100*ratio,'#ffda45')+bar(orgMax(g)?g.org:0,'#59eb78')
 });
 const main29=focus(),info=$('info29');
 let msg=pad(main29.id+1)+'　'+main29.name+'　组织度 '+orgText(main29)+'　'+status(main29)+'　'+(sel.length>1?'已选 '+sel.length+' 群':'兵力 '+main29.units.length+(main29.queue.length?' (+'+main29.queue.length+')':''));
 if(!sumCounts(main29.goal)&&!main29.units.length&&!main29.destroyed&&!main29.plan)msg='空群 · 点击单位卡或编制工坊部署　P 托管';
 if(info.textContent!==msg)info.textContent=msg;
 if(info.dataset.group!==String(main29.id)){info.dataset.group=main29.id;$('rows').children[main29.id]?.scrollIntoView({inline:'nearest',block:'nearest'})}
 let g=focus(),queue=g.queue[0],detail=[sel,g.entryBlocked,orgText(g),orgValue(g),g.routed,g.rally,g.auto,g.feed,g.goal,stat(g,'hp'),stat(g,'ammo'),g.units.map(u=>u.m),groupLocked(g),g.contact,g.waiting,g.adv,g.forming,sim.pilot,queue&&Math.ceil(queue.time),g.queue.length,g.cut,g.task].join('|');
 if(g.destroyed){
  signature='';$('detail').innerHTML='<h3>'+g.name+' · 已全歼</h3><p>退路被切断，已停止补员。请新建群或选择其他部队。</p>';return
 }
 if(signature!==detail){
 signature=detail;$('detail').innerHTML='<div class="head"><h3>'+pad(g.id+1)+'　'+g.name+'</h3><small>'+(sel.length>1?'多选 '+sel.length+' 群':g.routed?orgState(g):groupLocked(g)?'交战 · 优势 '+g.adv:modeName[g.task])+'</small></div>'+
 gateSelect(g)+formationTools(g)+orgMeter(g)+'<div class="mut" style="cursor:help" id="slotReadout"></div>'+['hp','ammo'].map((k,i)=>'<div class="metric">'+['战力','弹药'][i]+bar(stat(g,k),i?'#dfb672':'#84c4ae')+'<b>'+stat(g,k)+'%</b></div>').join('')+
 '<div class="labels">'+g.roster.map((v,k)=>v?'<button title="点击减少 1 个目标编制。现役小组保留至战损。" data-less="'+k+'">'+catalog[k].name+' <b>'+g.units.filter(u=>u.m===k).length+'/'+v+'</b></button>':'').join('')+'</div><div class="check"><label><input id="auto" type="checkbox" '+(g.auto?'checked':'')+'>自动补员</label><label><input id="supply" type="checkbox" '+(g.feed?'checked':'')+'>自动补给</label></div><div class="q">'+(g.routed?(g.rally?(sim.pilot?'重整中 · 恢复后等待 AI 调度':'重整中 · 组织度达到 60% 后待命'):'撤退中 · 已取消原有任务'):g.cut?'与基地失去连接':g.waiting?'兵力不足，援军在边缘集结':queue&&g.entryBlocked?'入口拥堵或失联 · 等待进场':queue?(g.forming?'集结中 · ':'部署中 · ')+catalog[queue.m].name+'　'+Math.ceil(queue.time)+' 秒　队列 '+g.queue.length:g.units.some(u=>u.spawn)?'援军正在归队':g.forming&&sim.pilot?(sim.paused?'继续推演后由 AI 编组':'AI 等待资金或集结出发'):g.forming&&!sumCounts(g.goal)?'':'<span class="mut">点击卡牌增编，或将卡牌拖入指定群</span>')+'</div>';
 $('detail').querySelectorAll('[data-kit]').forEach(n=>n.onclick=()=>quickBuild(g,+n.dataset.kit));
 $('gateSelect').onchange=e=>setGate(+e.target.value);
 $('auto').onchange=e=>{takeCommand();g.auto=e.target.checked};$('supply').onchange=e=>{takeCommand();g.feed=e.target.checked};
 $('detail').querySelectorAll('[data-less]').forEach(n=>n.onclick=()=>{takeCommand();let k=+n.dataset.less;adjustRoster(g,k,-1);let i=g.queue.findLastIndex(q=>q.m===k);if(i>=0){g.queue.splice(i,1);a.money+=catalog[k].price}toast('已调低目标编制，现役小组保留');hud()})
 }
 $('detail').classList.toggle('unstaffed',g.forming&&!g.units.length);updateKit(g);slotReadout(g);
 if(!$('fires').hidden){if(a.zone)$('zoneRead').textContent=zoneStatus(a.zone);$('usage').textContent=round(a.rate)+' / 分';$('guns').textContent=a.groups.flatMap(g=>g.units).filter(u=>u.k===4&&u.g.active&&u.ammo>=3).length+' 组可用'}
}
function fireUI(){
 let a=sim.sides[0];$('fires').innerHTML='<section><div class="title"><h3>炮兵调度</h3><em id="guns"></em></div>'+fireControls()+'<div class="title"><small>近期弹药消耗</small><b id="usage"></b></div><div class="title">射击频率<em id="freq">'+fireRateText(a.budget)+'</em></div><input id="budget" type="range" value="'+a.budget+'"><label><input id="manual" type="checkbox" '+(!a.manual?'checked':'')+'>按交战烈度自动分配</label><div id="weights" '+(!a.manual?'hidden':'')+'>'+objectives.map(o=>o.name).map((n,i)=>'<div class="title switch">'+keys[i]+'　'+n+'<em>'+a.weights[i]+'</em></div><input type="range" max="10" value="'+a.weights[i]+'">').join('')+'</div></section><section><h3>参与支援的群</h3>'+a.groups.map(g=>g.goal[4]||g.units.some(u=>u.k===4)?'<label><input type="checkbox" data-active="'+g.id+'" '+(g.active?'checked':'')+'>'+g.name+'</label>':'').join('')+'<p class="note">射程 0.6–5.65 公里，具体取决于型号，共享全军视野，可越过遮挡炮击已发现目标。同群各炮至少间隔 0.6 秒发射。远射散布更大，停车射击更准。频率越高，消耗越快。圈选后，勾选的群持续向区域射击，忽略自动选敌与分区权重。弹着点可能散出圈外。Shift+Q 清除。</p></section>';
 $('paintZone').onclick=selectBarrage;$('stopZone').onclick=()=>setBarrage(null);
 $('budget').oninput=e=>{takeCommand();$('budget').value=e.target.value;$('freq').textContent=fireRateText(+e.target.value);a.budget=+e.target.value};
 $('manual').onchange=e=>{takeCommand();$('manual').checked=e.target.checked;a.manual=!e.target.checked;$('weights').hidden=!a.manual};
 $('weights').querySelectorAll('input').forEach((b,i)=>b.oninput=()=>{a.weights[i]=+b.value;b.previousSibling.lastChild.textContent=b.value});
 document.querySelectorAll('[data-active]').forEach(b=>b.onchange=()=>{takeCommand();a.groups[b.dataset.active].active=b.checked;fireUI()});hud()
}
function modal(title,body,resetBtn=false){ $('box').classList.remove('mapbox');
 prevPause=sim.paused;sim.paused=true;hud();$('modal').hidden=false;
 $('box').innerHTML='<div class="title"><h2>'+title+'</h2><button id="x">✕</button></div>'+body+'<hr><div class="row"><button id="close" class="lite">'+(resetBtn?'返回沙盘':'关闭')+'</button>'+(resetBtn?'<button class="gold" id="restart">重新部署</button>':'')+'</div>';
 $('x').onclick=$('close').onclick=closeBox;
 if(resetBtn)$('restart').onclick=()=>{$('modal').hidden=true;reset();signature='';opening();selectTool('move');switchTab(false);hud()}
}
function closeBox(){if(generating)return; $('box').classList.remove('mapbox');$('modal').hidden=true;sim.paused=prevPause||!!sim.end;hud()}
$('help').onclick=()=>modal('河谷前线 · 作战简报','<p><em>目标</em>　你指挥蓝方。占领菱形据点，每处无争夺时每 5 秒得 1 分。平原地图另有四处方形枢纽，蓝方守 F、G，红方守 H、I。枢纽仅在被对手占领且无争夺时给对手每 5 秒加 1 分。率先达到 300 分或 25 分钟时领先即胜，同分加时。</p><p><em>战争迷雾</em>　亮区为当前视野，浅雾为已探索区域，深雾为未探索区域。敌方虚线兵牌只保留最后位置 65 秒。侦察车视野 2240 米，林中观察更远。山脊、房屋和密林阻挡观察与直射，火炮共享全军当前视野，可隔山射击。目标点归属和比分始终公开。</p><p><em>受击反应</em>　直射命中后，小组会短暂停步回击，或退到邻格再继续原命令。近景我方血条左侧白十字表示回击，黄箭头表示退避。间接炮击不触发此动作。</p><p><em>我方群牌</em>　上方黄条表示已归队小组数占目标编制的比例，含炮兵和补给，不含排队及赶往前线的补员。下方绿条表示当前组织度占上限的比例。</p><p><em>驻留</em>　每格可停 3 个友军小组，超员就近分流。行军时主动侧让、减速跟随，拥挤时仍可穿过友军。非步兵不能进入敌占格。</p><p><em>进场</em>　新兵和补员经本方地图边缘进入。点击北、中、南标记或在群详情指定入口。营地仍负责补给。指定入口失联或已满时等待。</p><p><em>区域炮击</em>　按 Q 从圆心拖出范围，持续轰炸，允许盲射。Shift+Q 恢复自动选敌。</p><p><em>开局</em>　双方各有 $2,160，初始兵力为零。点击右侧单位卡或打开编制工坊组建第一群，可在暂停时下单。按空格开始部署，按 P 交给 AI。敌方虚线兵牌为最后情报，接敌后显示实况。放大后，小组头顶的色标表示阵营，血条随受损程度由绿变黄、变红。各武器独立选敌、装填，可同时开火。每轮连射判定一次，共用本单位弹药。悬停单位卡查看武器参数，悬停群内武器就绪栏查看装填。</p>'+matchupTable()+'<p>直射命中率以开阔地半射程、双方静止为基准。近距离更准，远距离、双方移动和目标位于森林或城镇时更难命中。掩体和断补还会降低实际伤害。</p><p><em>自动接敌</em>　推进中的小组会在阵线附近主动接近敌人，进入射程即可开火。步兵优先寻找掩体，机步边走边打，坦克远距离停稳射击。友军挡住射界时尝试侧移。穿插保持行军，停止命令原地迎敌。悬停单位卡查看距离。</p><p><em>机动交火</em>　行进间可开火，命中率降低。基础 2S3 满频率装填需 7.5 秒，同群各炮错开 0.6 秒发射。散布半径随距离由 340 米增加到 580 米，移动时散布半径再增加 50%，按实际落点结算，炮击不会改变部队路线。补给车在主力后方约两格跟随，遇敌主动后撤。</p><p><em>AI 托管</em>　按 P 开关。蓝方沿用对手的决策规则，调度预备队、增编并分配炮火。开局 6 秒投入预备群，每 12 秒评估主攻方向，抽调稳固防线的多余兵力。每 5 秒检查编组，优先补齐基地的新群。集结后分正面、两翼和后方预备队。前排出现空缺时，预备队前移接替。托管期间新建空群不会结束托管。当前命令继续执行，重整后自动再出发。托管不会解除暂停。选择部队、近观和调速不影响托管，手动下令或调整编制、火力会接回指挥权。新局默认手动。</p><p><em>新建群</em>　9 套预设各 20 组，编制工坊可保存自定义模板，群数和群内小组数均不限。每群可同时部署两个小组。手动可逐张加入兵牌，也可在空群或未成形的新群下选择快速编组，价格仅计缺少的兵牌。AI 优先补齐基地的新群，剩余资金够买整群时会连续组建，多个群可同时集结，直至余额不足。退出托管后已付费的部署继续，集结完成后等待指令。</p><p><em>指挥</em>　多群推进时平分阵线，多群穿插时每个群走完整路线。行军可穿过友军，每格可停 3 个友军小组。直射需要射界，前方有友军时会尝试向侧面展开。点选兵牌或按 1–9，Shift 多选。右键移动，A 画推进线，D 画穿插线，穿插需从入口拖至出口。接敌后仍可重新画线。A 与 D 互相替换。R 全群撤退，Z 撤销，Esc 取消绘线。</p><p><em>推进</em>　蓝线是目标阵线，直射小组到线展开，火炮和补给在后方支援。</p><p><em>穿插</em>　金线是整群行军路线。按 D 后可选单列、双列、三列，再从入口画至出口。侦察在前，火炮、补给殿后。按落笔顺序通过各段，受阻时等待，抵达出口就地警戒。</p><p><em>群指挥</em>　接敌后仍能改线，重画只更新同类任务。在右下「作战序列」中点击 × 取消对应线，开局预设目标不计入手绘线。放大后能观察班组，选择与下令以群为单位。</p><p><em>近观</em>　J 切换交火近景，K 切换战场，Esc 返回。没有交火时可近看选中群。滚轮拉近查看班组，空格暂停，支持倍速。近观期间左键拖动镜头，返回后恢复框选。</p><p><em>沙盘</em>　Tab 展开地图，O 切换 45° 沙盘和垂直俯视，点击右上角小地图定位，滚轮缩放，按住中键拖动地图。左键拖框选群，Shift 追加选择，双击列表定位，F 全图，G 网格，V 控制区，T 等高线，B 隐藏兵牌。放大后显示小组，悬停查看地形和兵牌详情。斜线表示失联控制区。</p><p><em>地图与通行</em>　双湖谷两侧基地与各据点等距。北线 A 可沿林间山路绕行。中线 B 为桥头镇，步兵可从桥两侧泅渡，无桥模式下镇内有陆路。南线 C 视野开阔，可沿湖岸或外侧公路穿插。N 打开生成器，选择边长、地形、数字种子和允许泅渡的兵种。≈ 表示可泅渡。地图上悬停查看本格速度，右上角小地图上方为北。打开生成器只会暂停，确认生成会重置战局。</p><p><em>敌占格</em>　即使只有一个敌方小组，机步、坦克、侦察、火炮和补给也不能驶入其所在的六边格。推进时在格外交火，穿插时可从侧方绕行。步兵可以进格近战。敌人撤走后继续原命令。</p><p><em>组织度</em>　按实到小组取平均，步兵 220、机步 200、侦察 130、坦克 90、火炮 80，补给车不计。显示当前点数和上限，编制变化时保持原有比例。持续交战、承受伤害和损失班组会降低组织度，断补时交战消耗更快。降到 40% 预警，20% 自动向附近友方控制区后撤，清除当前任务。主力被敌方控制区包围、无退路时全歼，取消补员并退还未部署兵牌的费用。脱战 3 秒后恢复，正常野外每秒恢复 1.3 点，重整或在基地每秒恢复 3.6 点，重整至 60% 后待命。R 仍可手动撤回基地。</p><p><em>资源</em>　双方开局各有 $2,160。开局前可调整双方的收入倍率，开战后锁定，重新部署保留设置。每分钟收入为（$180 + $1,080 × 全局烈度）× 收入倍率。近期交火伤害提高烈度，约 13 秒无交火衰减一半。点击卡牌增编或拖入群。补给车在基地免费装满弹药，前往部队补给并在脱战时维修。点击编制标签可调低补员目标。</p>');
$('again').onclick=()=>modal('重新部署','<p>将重置本局的兵力、资源、计分和命令。</p>',true);
$('journal').onclick=()=>modal('战况记录',sim.events.map(([t,m])=>'<p><em>'+t+'</em>　'+m+'</p>').join(''));
$('run').onclick=()=>{if(sim.end)return finish();sim.started=true;sim.paused=!sim.paused;hud()};
function finish(){modal(sim.end,'<p>作战用时　'+timeStr(sim.t)+'</p><p>蓝方 '+sim.sides[0].score+' 分　 /　红方 '+sim.sides[1].score+' 分</p><p>我方损失 '+sim.sides[0].loss+' 个小组，敌方损失 '+sim.sides[1].loss+' 个小组。</p>',true)}
document.querySelectorAll('[data-speed]').forEach(b=>b.onclick=()=>{sim.speed=+b.dataset.speed;hud()});


function matchupTable(){
 const names=spec.map((v,k)=>k===2?'坦克':v[6]);
 let head=['武器类型',...names].map(n=>'<th>'+n+'</th>').join('');
 let rows=Object.values(fireProfiles).concat([matchup[4]]).map((row,k)=>{
  let values=row.map(v=>'<td class="'+(v>1?'bonus':v<1?'penalty':'')+'">'+v.toFixed(2)+'</td>').join('');
  return '<tr><th>'+['步枪','机枪','重机枪','机炮','火箭筒','反坦克导弹','主炮','轻炮','榴弹炮'][k]+'</th>'+values+'</tr>'
 }).join('');
 return '<p><em>武器克制</em>　横向查目标，基础伤害乘以对应系数。绿色为加成，橙色为减伤。补给车不攻击。</p><div class="matchups"><table><thead><tr>'+head+'</tr></thead><tbody>'+rows+'</tbody></table></div>'
}

function cash(value){return '$'+value.toLocaleString('en-US')}
function openingHUD(){
 const locked=sim.started||sim.ticks>0;
 $('startSettings').hidden=locked;
 $('incomeScale').disabled=locked;
 if(locked)return;
 $('incomeScale').value=incomeMultiplier;
 $('multiplier').textContent=incomeMultiplier+'×';
 $('incomeScale').setAttribute('aria-valuetext',incomeMultiplier+' 倍');
 $('baseIncome').textContent='平静 '+cash(income(0))+'/分';
 $('maxIncome').textContent='满烈度 '+cash(income(1))+'/分'
}
function setIncome(value){
 if(sim.started||sim.ticks)return;
 incomeMultiplier=value;hud()
}
$('incomeScale').oninput=e=>setIncome(+e.target.value);
$('startDefault').onclick=()=>setIncome(1);

