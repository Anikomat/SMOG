const stage=document.getElementById('stage'),tube=document.getElementById('tube')
const parts={
 settings:'M3 6h7m4 0h7M3 12h12m4 0h2M3 18h3m4 0h11M10 4h4v4h-4zM15 10h4v4h-4zM6 16h4v4H6z',
 exit:'M11 3H4v18h7M9 12h12m-5-5 5 5-5 5',next:'M8 5l7 7-7 7',back:'M15 5l-7 7 7 7',
 jet:'M12 2l2 4v3l8 6v2l-9-3v5l3 2h-8l3-2v-5l-9 3v-2l8-6V6z',
 emblem:'M3 3h18v12l-9 7-9-7zM6 7h12v6H6z M6 7l12 6M6 13l12-6M9 16l3 2 3-2',
 armor:'M3 3h18v12l-9 7-9-7zM6 10a6 3.4 0 1 0 12 0 6 3.4 0 1 0-12 0M9 16l3 2 3-2',
 wing:'M3 3h18v12l-9 7-9-7zM6 8h4l2 3 2-3h4M6 11h3l3 4 3-4h3'}
const ico=(i,c='')=>`<svg aria-hidden="true" class="${c}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="${i==='emblem'||i==='armor'||i==='wing'?1.45:1.9}" stroke-linejoin="miter" stroke-linecap="square"><path d="${parts[i]}"/></svg>`
function word(){
 return `<svg class="word" viewBox="0 0 326 86" fill="currentColor" role="img" aria-label="SMOG">
 <path d="M0 12 12 0H34V17H22V33L62 40 73 51V74L61 86H39V69H51V55L10 47 0 37ZM39 0H61L73 12V26H51V17H39ZM0 60H22V69H34V86H12L0 74Z"/>
 <path d="M82 0H103L125 41 146 0H167V86H146V38L130 70H120L103 38V86H82Z"/>
 <path d="M176 12 188 0H210V17H198V69H210V86H188L176 74ZM215 0H237L249 12V74L237 86H215V69H227V17H215Z"/>
 <path d="M258 12 270 0H290V17H280V69H290V86H270L258 74ZM295 0H314L326 12V28H305V17H295ZM292 37H326V86H295V69H305V54H292Z"/>
 </svg>`
}
const presets=[
 ['机械化合成','emblem','步战车伴随步兵，装甲和炮兵支援推进。',[1,19,22,4,25,7,34,10,13,43,16,49,58,61,55,64,70]],
 ['重装突破','armor','将主战坦克集中在进攻正面，配属防空与重炮。',[1,21,28,8,35,10,37,14,46,16,49,58,62,55,64,73]],
 ['快速机动','wing','侦察车引导轮式部队前出，攻击机提供近地支援。',[0,19,22,25,3,30,10,36,40,43,52,58,55,63,70]]
]
const pages=['步兵','装甲','支援','空军'],roles=[[0,6,7,1,8,9],[2,10,11,3,12,13],[19,20,4,14,15,5,16,17],[21,22,23,18,24]]
const defaults=()=>({active:0,kits:presets.map(p=>p[3].slice()),map:7,duration:30,money:2160,dim:false,large:false,clean:false,clear:false})
let saved=defaults()
try{const o=JSON.parse(localStorage.getItem('smog-menu-1'));if(o?.kits?.length===3)saved={...saved,...o}}catch{}
const save=()=>{try{localStorage.setItem('smog-menu-1',JSON.stringify(saved))}catch{toast('本次调整仅在当前页面保留')}}
let screen='home',focus=0,edit=0,drafts,category=0,origin='home',room='host',ip='',timer
const names=['单人遭遇战','局域网对战','卡组整备','系统设置','退出游戏']
const actions=['solo','lan','deck','settings','quit']
const n2=n=>String(n).padStart(2,'0')
function size(){
 const s=Math.min(innerWidth/1440,innerHeight/900)
 const w=innerWidth/s,h=innerHeight/s
 tube.style.setProperty('--s',s)
 tube.style.setProperty('--w0',w+'px')
 tube.style.setProperty('--h0',h+'px')
 tube.style.setProperty('--fit',Math.min(w/1600,h/900))
}
addEventListener('resize',size);size()
function toast(t){clearTimeout(timer);stage.querySelector('.toast')?.remove();stage.insertAdjacentHTML('beforeend','<div role="status" class="toast">'+t+'</div>');timer=setTimeout(()=>stage.querySelector('.toast')?.remove(),2000)}
function btn(id,title,mode='flat',icon=''){return `<button data-a="${id}" class="${mode}">${icon==='back'?ico(icon):''}${title}${icon&&icon!=='back'?ico(icon):''}</button>`}
hangBoard()
const keys=['N','F2','B','F6','ESC']
const stamps=[field.symbols.run,[0x3c,0x24,0x3c,0x18,0x7e,0x66,0x66],
 [0x7e,0x42,0x7e,0x00,0x7e,0x00,0x7e],[0x18,0x5a,0x7e,0xe7,0x7e,0x5a,0x18],field.symbols.retreat]
function stamp(rows){
 let path=''
 rows.forEach((bits,y)=>{for(let x=0;x<8;x++)if(bits&(128>>x))path+='M'+x+' '+y+'h1v1h-1z'})
 return `<svg viewBox="0 0 8 7" aria-hidden="true" fill="currentColor" shape-rendering="crispEdges"><path d="${path}"/></svg>`
}
// Draw the same bitmap font used by the in-game console, with unscaled source pixels.
const atlas=new Image(),letterCache=new Map()
atlas.src=field.atlas
function lettering(label,spacing=1){
 if(!atlas.naturalWidth||[...label].some(c=>!field.glyphs[c]))return label
 const key=spacing+'/'+label
 if(letterCache.has(key))return letterCache.get(key)
 const chars=Array.from(label,c=>field.glyphs[c]),page=document.createElement('canvas')
 page.width=chars.reduce((w,g)=>w+g[2]+spacing,0)-spacing
 page.height=16
 const ctx=page.getContext('2d')
 let offset=0
 for(const [x,y,w] of chars){ctx.drawImage(atlas,x,y,w,16,offset,0,w,16);offset+=w+spacing}
 const out=`<span class="field" style="--w:${page.width};mask-image:url(${page.toDataURL()})">${label}</span>`
 letterCache.set(key,out)
 return out
}
function home(){
 const ids=saved.kits[saved.active],n=presets[saved.active][0]
 return `<div class="osd play">PLAY ▶</div><div class="osd timer">SP　<span id="counter"></span></div><div class="command">
 <div class="logo">${word()}</div>
 <nav aria-label="主菜单">${names.map((name,i)=>`<button aria-label="${name}" data-i="${i}" data-a="${actions[i]}" class="${focus===i?'active':''}">
 ${stamp(stamps[i])}<b>${lettering(name,2)}</b><kbd>${lettering(keys[i],0)}</kbd>
 </button>`).join('')}</nav></div>
 <button class="equipped" data-a="current" aria-label="当前卡组 ${n}">${stamp(field.symbols.newMap)}${lettering(n)}<span class="stock">${lettering(n2(ids.length)+' / 18',0)}</span></button>`
}
function layout(title,tag,body,footer){return `<div class="inner"><header>${word()}<div class="divider"></div><h1>${title}</h1><small>${tag}</small></header><div class="body">${body}</div><footer>${btn('back','返回','flat','back')}${footer}</footer></div>`}
const choice=(act,i,title,on,last='')=>`<button class="choice ${on?'sel':''}" data-a="${act}" data-v="${i}"><span class="seq">${n2(i+1)}</span>${title}<small>${last}</small></button>`
const select=(name,title,options,format)=>`<label class="setting">${title}<select data-set="${name}">${options.map(x=>`<option value="${x}" ${saved[name]===x?'selected':''}>${format(x)}</option>`).join('')}</select></label>`
function solo(){
 const m=maps[saved.map]
 return layout('单人遭遇战','战前部署',`
 <section class="pane side"><div class="heading">选择战场</div>${maps.map((m,i)=>choice('map',i,m.name,i===saved.map,m.km+' km')).join('')}</section>
 <section class="pane"><div class="row spread heading"><b>${m.name}</b><span>${m.km} × ${m.km} km　/　${m.points.length} 个据点</span></div><div class="map"><canvas id="plot" width="531" height="531"></canvas>${pins(m)}</div></section>
 <section class="pane setup"><h2>${m.name}</h2><p>${m.brief}</p><div class="line"></div><div class="heading">出战卡组</div>${btn('deck',presets[saved.active][0],'flat','next')}<p style="min-height:0">${saved.kits[saved.active].length} 个型号　·　${presets[saved.active][2]}</p><div class="line"></div>${select('duration','作战时长',[15,25,30,45,60,0],x=>x?x+' 分钟':'不限时')}${select('money','初始资金',[600,1200,2160,3000,4500,6000],x=>'$ '+x)}<div class="setting">对手<span>电脑指挥官</span></div></section>`,
 '<div class="note">□ 我方据点　　 ◇ 敌方据点　　 ○ 中立据点</div>'+btn('brief','查看部署简报','hot','next'))
}
const loc=i=>roles.findIndex(row=>row.includes(Math.floor(i/3)))
function card(i){
 const [name,role,price]=units[i],k=i%3*24+Math.floor(i/3)
 const im=i>=72?`<span class="chip jet">${ico('jet')}</span>`:`<span class="chip" style="background-position:${(k%6)*20}% ${Math.floor(k/6)*100/11}%"></span>`
 return `<button data-a="equip" data-v="${i}" aria-pressed="${drafts[edit].includes(i)}" class="unit ${drafts[edit].includes(i)?'in':''}">${im}<div><b>${name}</b><small>${role}　$${price}</small></div></button>`
}
function deck(){
 const ids=drafts[edit],list=roles[category].flatMap(i=>[i*3,i*3+1,i*3+2])
 return layout('卡组整备','装备选择',`
 <section class="pane decklist"><div class="heading">我的卡组</div>${presets.map(([n],i)=>choice('kit',i,n,i===edit,i===saved.active?'现役':'')).join('')}<div class="line"></div><p>${presets[edit][2]}</p><div class="line"></div><div class="heading">已选型号</div>${pages.map((p,i)=>`<div class="row spread" style="margin-top:12px;font-size:18px">${p}<span class="mono">${n2(ids.filter(id=>loc(id)===i).length)}</span></div>`).join('')}</section>
 <section class="pane library"><div class="row spread"><div class="tabs">${pages.map((p,i)=>`<button class="tab ${i===category?'sel':''}" data-a="category" data-v="${i}">${p}</button>`).join('')}</div><small>装备库　75</small></div>
 <div class="row" style="text-align:center">${['70 年代','80 年代','90 年代'].map(s=>`<small style="flex:1">${s}</small>`).join('')}</div>
 <div class="grid ${category===2?'support':''}" id="pool">${list.map(card).join('')}</div>
 <div class="desc" id="detail">点选型号加入或移出卡组。价格为战局内采购费用。</div></section>
 <section class="pane chosen"><div class="row spread"><h2>${presets[edit][0]}</h2><b class="mono amber" style="font-size:22px">${ids.length} / 18</b></div><div class="meter"><i style="width:${ids.length/18*100}%"></i></div>
 <div class="grid">${[...ids].sort((a,b)=>loc(a)-loc(b)||a-b).map(i=>`<button data-a="equip" data-v="${i}" class="remove">${units[i][0]}<span>×</span></button>`).join('')}</div>${btn('reset','恢复本组预设')}</section>`,
 '<div class="note">每组最多携带 18 个型号，至少保留一种可占点的地面单位。</div>'+btn('apply','保存并启用','hot','next'))
}
const popup=(title,body,footer)=>`<div role="dialog" aria-label="${title}" class="dialog"><h2>${title}</h2><div class="line"></div>${body}<footer>${footer}</footer></div>`
function dialog(){
 const back=btn('back','返回','flat','back')
 if(screen==='settings')return popup('系统设置',`<div class="setting">显示模式${btn('full',document.fullscreenElement?'退出全屏':'进入全屏')}</div>${[['dim','降低屏幕亮度'],['clean','关闭录像纹理'],['clear','关闭彩色拖影'],['large','放大菜单字体']].map(([k,n])=>`<label class="setting">${n}<input type="checkbox" data-set="${k}" ${saved[k]?'checked':''}></label>`).join('')}<p>显示设置仅作用于本地原型。</p>`,back)
 if(screen==='lan')return popup('局域网对战',`<div class="row">${choice('room',0,'创建房间',room==='host')}${choice('room',1,'加入房间',room==='join')}</div><div class="line"></div>${room==='host'?`${select('map','战场',maps.map((_,i)=>i),i=>maps[i].name)}`:'<label class="setting">房主 IPv4 地址<input type="text" id="ip" maxlength="15" placeholder="192.168.1.10"></label>'}<div class="setting">出战卡组${btn('deck',presets[saved.active][0],'flat','next')}</div><p>局域网界面预览，不会建立真实连接。</p>`,back+btn('lobby','预览房间','hot'))
 if(screen==='lobby')return popup('对战房间',`<div class="row spread"><b class="amber">${room==='host'?maps[saved.map].name:'房主 '+ip}</b><small>本地预览</small></div><div class="line"></div><div class="setting">我方<span>${presets[saved.active][0]}</span></div><div class="setting">对方<span class="muted">未连接</span></div>`,btn('back','离开房间'))
 if(screen==='brief')return popup('部署简报',`<div class="setting">战场<b class="amber">${maps[saved.map].name}</b></div><div class="setting">卡组<b>${presets[saved.active][0]} · ${saved.kits[saved.active].length} 个型号</b></div><div class="setting">目标积分<b>${saved.map===1?600:1000}</b></div><div class="setting">开局条件<b>$${saved.money}　/　${saved.duration?saved.duration+' 分钟':'不限时'}</b></div><p>主力群牌入圈，持续 10 秒完成占领。双方同时入圈，争夺进度暂停。</p><p>指挥界面可试排路线，交战与兵力数据仅作示意。</p>`,back+btn('home','回主菜单')+btn('field','预览指挥界面','hot'))
 if(screen==='reset')return popup('恢复本组预设？','<p>当前卡组的装备选择将恢复到初始方案。保存后生效。</p>',back+btn('restore','恢复','hot'))
 if(screen==='discard')return popup('放弃未保存的改动？','<p>返回后将保留上次保存的卡组。</p>',back+btn('drop','放弃改动','hot'))
 if(screen==='quit')return popup('退出游戏？','<p>已保存的卡组与设置将保留在本机。</p>',back+btn('leave','退出预览','hot'))
 if(screen==='off')return popup('SMOG','<p>预览已结束，可以关闭此标签页。</p>',btn('home','重新进入','hot'))
}
function paint(){
 document.body.classList.toggle('dim',saved.dim);document.body.classList.toggle('large',saved.large)
 tube.classList.toggle('clean',!!saved.clean);tube.classList.toggle('clear',!!saved.clear);tube.classList.toggle('home',screen==='home')
 tube.classList.toggle('fieldview',screen==='field')
 stage.innerHTML=screen==='field'?battle():screen==='home'?home():screen==='solo'?solo():screen==='deck'?deck():dialog()
 if(screen==='home')osd()
 if(screen==='field')radar()
 if(screen==='solo')traceMap(maps[saved.map])
 if(document.getElementById('ip'))document.getElementById('ip').value=ip
}
function jump(to){screen=to;paint()}
function highlight(i){focus=i;stage.querySelectorAll('nav button').forEach((el,j)=>el.classList.toggle('active',j===i))}
function showDetail(i){let e=document.getElementById('detail');if(e)e.innerHTML='<b class="amber">'+units[i][0]+'</b>'+units[i][3]}
function back(){
 if(screen==='deck')return jump(JSON.stringify(saved.kits)!==JSON.stringify(drafts)?'discard':origin)
 jump(({field:'brief',brief:'solo',lobby:'lan',discard:'deck',reset:'deck',home:'quit'})[screen]||'home')
}
async function full(){try{if(document.fullscreenElement)await document.exitFullscreen();else await document.documentElement.requestFullscreen()}catch{toast('请用浏览器全屏快捷键')}}
document.addEventListener('fullscreenchange',()=>{if(screen==='settings')paint()})
function act(a,v){
 if(a==='back')return back()
 if(a==='field')return openField()
 if(screen==='field'&&fieldAction(a,v))return
 if(a==='current')a='deck'
 if(a==='deck'){origin=screen;edit=saved.active;drafts=saved.kits.map(x=>x.slice());category=0;return jump('deck')}
 if(a==='full')return full()
 if(a==='leave'){if(document.fullscreenElement)document.exitFullscreen();return jump('off')}
 if(a==='drop')return jump(origin)
 if(a==='restore'){drafts[edit]=presets[edit][3].slice();return jump('deck')}

 if(a==='room'){room=v?'join':'host';return paint()}
 if(a==='lobby'&&room==='join'&&!(ip.split('.').length===4&&ip.split('.').every(q=>/^\d{1,3}$/.test(q)&&Number(q)<=255)))return toast('请输入完整的 IPv4 地址')
 if(a==='map'){saved.map=v;save();return paint()}
 if(a==='kit'){edit=v;return paint()}
 if(a==='category'){category=v;return paint()}
 if(a==='equip'){
   const pool=document.getElementById('pool'),scroll=pool.scrollTop,ids=drafts[edit]
   if(ids.includes(v))ids.splice(ids.indexOf(v),1)
   else if(ids.length>=18)return toast('已选满 18 个型号，请先移除一种装备')
   else ids.push(v)
   paint();document.getElementById('pool').scrollTop=scroll;showDetail(v);return
 }
 if(a==='apply'){
   const invalid=drafts.findIndex(ids=>!ids.some(id=>loc(id)<2))
   if(invalid!==-1)return toast('请为「'+presets[invalid][0]+'」选择可占点的地面单位')
   saved.kits=drafts.map(x=>x.slice());saved.active=edit;jump(origin);save();return
 }
 jump(a)
}
stage.addEventListener('click',e=>{if(screen==='field')markPlan(e);const b=e.target.closest('[data-a]');if(b)act(b.dataset.a,Number(b.dataset.v))})
function hover(e){let b=e.target.closest('button');if(b?.dataset.i!==undefined){
 if(e.type==='pointermove'&&document.activeElement!==b&&document.activeElement.closest('button'))document.activeElement.blur()
 highlight(Number(b.dataset.i))
};if(b?.dataset.a==='equip')showDetail(+b.dataset.v)}
stage.addEventListener('pointermove',hover);stage.addEventListener('focusin',hover)
stage.addEventListener('input',e=>{if(e.target.id==='ip')ip=e.target.value})
stage.addEventListener('change',e=>{const k=e.target.dataset.set;if(!k)return;saved[k]=e.target.type==='checkbox'?e.target.checked:Number(e.target.value);save();paint()})
addEventListener('keydown',e=>{
 if(e.key==='F11'){e.preventDefault();return full()}
 if(e.key==='Escape'){e.preventDefault();return back()}
 if(screen==='field')return fieldKey(e)
 if(screen!=='home')return
 if(e.repeat&&e.key==='Enter')return e.preventDefault()
 const shortcut={n:'solo',N:'solo',F2:'lan',b:'deck',B:'deck',F6:'settings'}[e.key]
 if(shortcut){e.preventDefault();act(shortcut);return}
 if(['ArrowUp','ArrowDown','ArrowLeft','ArrowRight'].includes(e.key)){
  e.preventDefault()
  highlight((focus+(['ArrowUp','ArrowLeft'].includes(e.key)?actions.length-1:1))%actions.length)
  stage.querySelectorAll('nav button')[focus].focus({preventScroll:true})
 }
 if(e.key==='Enter'&&!e.repeat&&!document.activeElement.closest('button:not(nav button)')){e.preventDefault();act(actions[focus])}
})
atlas.decode().then(()=>{if(screen==='home')paint()}).catch(()=>{})
paint()
