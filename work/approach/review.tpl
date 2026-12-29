<!doctype html>
<html lang="zh-CN">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>村口接敌 · 河谷前线</title>
<style>
:root{color-scheme:dark;--bg:#071119;--text:#dbe9ed;--rule:#2b4751;--dim:#9bb6bd;--gold:#f1bf67;--aqua:#83ebe2;--bad:#ffa98c}
*{box-sizing:border-box}body{margin:0;color:var(--text);font:15px/1.65 "Microsoft Yahei",sans-serif;background:linear-gradient(175deg,#10242e,transparent 360px),var(--bg)}
main{width:min(96%,1760px);margin:auto;padding:24px 0 60px}header,.bar,.modes,figcaption,.controls,.times,.tabs,.summary{display:flex;align-items:center;gap:10px;flex-wrap:wrap}header,figcaption,.bar{justify-content:space-between}
h1,h2,h3,p,figure{margin:0}h1,h2{line-height:1.3;letter-spacing:.02em}h1{font-size:27px}h2{font-size:21px}
header{border-bottom:1px solid var(--rule);padding-bottom:15px}header small{color:var(--gold);line-height:1.9;letter-spacing:.12em}
p{color:var(--dim);margin:.5em 0}small{color:var(--dim)}a{color:var(--aqua);text-underline-offset:4px}button{font:inherit;background:#0e2029;border:1px solid #3b5a67;color:var(--text);padding:6px 13px;cursor:pointer;border-radius:1px}
button:hover,button:focus-visible{background:#22444d;border-color:var(--aqua)}button[aria-pressed=true],#play{background:#143737;color:var(--aqua);border-color:#528f8b}
.bar{margin:15px 0 10px;gap:3px 12px}.bar>p{margin:0}.modes,.tabs{gap:3px}.modes button,.tabs button{font-size:14px;line-height:1.5}
.footage{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:12px}.footage:not([data-mode=both]){grid-template-columns:minmax(0,1fr);max-width:min(100%,1300px);margin:auto}
.footage[data-mode=old] #candidate,.footage[data-mode=new] #original{display:none}
figure{background:#09161f;border:1px solid var(--rule);min-width:0}figcaption{padding:6px 13px;border-left:3px solid var(--gold);gap:4px}#candidate figcaption{border-color:var(--aqua)}figcaption small{font-size:13px}video{display:block;width:100%;aspect-ratio:1.6;background:#03090d;object-fit:contain}
.controls{padding:13px 0 10px}.controls input{accent-color:var(--aqua);flex:1;min-width:120px}output,.num,td,.time{font:15px/1.6 Consolas,"Microsoft Yahei",monospace;font-variant-numeric:tabular-nums}#play{min-width:79px;font-weight:bold}
.times{gap:6px;margin:0 0 10px}.times button{padding:4px 10px;font-size:14px;white-space:nowrap}.time{color:var(--gold);margin-right:7px}.note{background:#0e2029;border-left:3px solid #598b96;padding:11px 16px;line-height:1.7}
.explain{display:flex;gap:8px 20px;flex-wrap:wrap;margin:9px 0 6px;color:#b3c7cd;font-size:14px}.explain i{font-style:normal;color:var(--aqua);font-weight:bold}.explain i.yellow{color:var(--gold)}.explain i.ivory{color:#fff1be}
section{margin-top:32px;padding-top:22px;border-top:1px solid var(--rule)}.scroll{overflow-x:auto;margin:10px 0}table{width:100%;border-collapse:collapse;white-space:nowrap;text-align:right}td,th{padding:8px 14px;border-bottom:1px solid #1c343e}td:first-child,th:first-child{text-align:left}th{color:var(--dim);font-weight:400;background:#0f2029}td:first-child{font-family:"Microsoft Yahei",sans-serif}tbody tr:nth-child(even){background:#0a1922}.new,.better{color:var(--aqua)}.down{color:var(--bad)}.summary{margin:16px 0;gap:16px 30px}.summary strong{font-size:21px;color:var(--aqua);margin-right:6px}.summary span{color:var(--dim)}.foot{font-size:14px;margin-top:26px}
details{margin-top:18px}summary{cursor:pointer;color:var(--aqua)}#error{color:var(--bad)}button:disabled{opacity:.5}
@media(max-width:850px){.footage{grid-template-columns:1fr}main{width:94%;padding-top:12px}.controls{gap:7px}.controls input{order:5;flex-basis:100%}h1{font-size:24px}td,th{padding:7px 9px}figcaption{font-size:14px}.summary{gap:7px 18px}.note{font-size:14px}}
.inspect{margin:12px auto;max-width:1440px}.inspect img{display:block;width:100%;height:auto;border:1px solid var(--rule);image-rendering:pixelated}.inspect .bar{align-items:baseline}.inspect .tabs{padding:4px 0}
#components tr.chosen td{color:var(--aqua);background:#10282e}
</style>
<main>
<header><div><small>河谷前线　/　实机对照</small><h1>村口接敌</h1></div><div class="modes" id="modes"><button data-val="both" aria-pressed="true">并排看</button><button data-val="old">只看原版</button><button data-val="new">只看新版</button></div></header>
<div class="bar"><p>同一条推进线、同一批部队和相同镜头。两场都由 Godot 独立推演。</p><small>1 倍游戏速度　·　无声　·　1440 × 900</small></div>
<div class="footage" data-mode="both" id="footage">
<figure id="original"><figcaption><b>调整前</b><small>按固定节奏交替停步</small></figcaption><video muted playsinline preload="auto" src="../work/approach/before.mp4" poster="../work/approach/prior/field034.png"></video></figure>
<figure id="candidate"><figcaption><b>调整后</b><small>按视线、武器就绪和地形决定谁留下</small></figcaption><video muted playsinline preload="auto" src="../work/approach/coordination.mp4" poster="../work/approach/field034.png"></video></figure>
</div>
<div class="controls"><button id="play">播放</button><input type="range" id="scrub" min="0" max="971" value="0" step="1" aria-label="同步定位视频帧"><output id="clock">00.0 / 38.1 秒</output><button id="slow" aria-pressed="false">半速</button><button id="restart">回到开头</button></div>
<div class="times"><button data-tick="64"><span class="time">07.7</span>展开</button><button data-tick="104"><span class="time">17.1</span>班内交替</button><button data-tick="134"><span class="time">24.2</span>战车支援</button><button data-tick="154"><span class="time">28.9</span>继续前压</button><button data-tick="188"><span class="time">36.9</span>村口全景</button></div>
<div id="error" role="alert"></div><div class="note" id="caption"></div>
<div class="explain"><span><i>▪▪</i> 青点表示移动方向</span><span><i class="yellow">└─┘</i> 黄条表示掩护</span><span><i class="ivory">●</i> 白点表示刚开火</span><span><i class="yellow">═</i> 双黄条表示战车支援</span><span>绿线标出短绕行</span></div>
<p>按空格播放或暂停，左右键逐帧查看。白点能和机动、掩护同时出现。游戏中按住 C 临时显示分工。</p>
<details id="guide"><summary>查看编制、班内分工和射界的实机图解</summary>
<div class="inspect">
<div class="bar"><div class="tabs" id="shots"><button data-val="group-roster" aria-pressed="true">选中战斗群</button><button data-val="roster-mixed" aria-pressed="false">混编与轮换</button><button data-val="roster-aggregate" aria-pressed="false">多群合计</button><button data-val="roster" aria-pressed="false">同班分工</button><button data-val="probe" aria-pressed="false">开阔地 432 米</button><button data-val="probe-limits" aria-pressed="false">树林后 702 米</button></div><small>点图看原尺寸</small></div>
<p id="hint"></p>
<a id="large" href="../work/approach/group-roster.png"><img id="example" width="1440" height="900" loading="lazy" src="../work/approach/group-roster.png" alt="左下方的选中战斗群编制"></a>
<p>近景时，在所选群的士兵身上按住 C，再移动鼠标。上排是班组视野，下排是武器射界。从左到右对应到鼠标之间的 24 个采样点，青色表示可见，绿色表示可以直射，红色表示遮挡，灰色表示超出区间。视野和射界不保证命中。</p>
</div></details>
<section><h2>换一张图，还会这样打吗？</h2>
<div class="bar"><p>双方使用相同的预设编制和命令，每局观察 4 分钟。下表比较同图、同种子的两次推演。</p><div class="tabs" id="maps"></div></div>
<div class="scroll"><table><thead><tr><th id="pairCount">固定部署</th><th>调整前</th><th>调整后</th><th>平均变化</th><th>配对变化的 95% 区间</th></tr></thead><tbody id="fixed"></tbody></table></div>
<p>步兵协同统计只看接敌且仍在推进的班组。第一项要求同一模拟步内，一人移动、另一人停稳并实际开火。短局结果包括双方，不能直接当作对战胜率。</p>
<details><summary>查看指标口径</summary><p>掩体按士兵脚下的森林或城镇地块统计。暴露与间距按一线班组中心统计。可见性取自战后记录，游戏中的模型读不到敌方观察结果。连续暴露先取每个发生过暴露的班组的最长一次，再取局内第 90 百分位。百分比的变化用百分点表示。</p><p>区间对每张地图内的成对种子进行 3,000 次有放回重采样，保持地图权重相同。每张图只有 8 组，区间用于看波动。表格里的战损按游戏资金计。</p></details>
</section>
<section id="isolated" hidden><h2>是哪项变化起了作用？</h2>
<p>同一套 32 个场景，每次只关闭一项，或只开一项。班内交替对掩护射击的影响最明显。到线后再找掩体会增加移动时暴露的比例，也缩短了连续暴露时长的第 90 百分位。</p>
<div class="scroll"><table><thead><tr><th>启用的行为</th><th>同班掩护射击</th><th>接敌时在掩体</th><th>移动步兵在掩体</th><th>班组移动中暴露</th><th>双方战损</th></tr></thead><tbody id="components"></tbody></table></div>
<p>前 3 项只统计正在推进且接敌的步兵。第 4 项统计所有正在移动的一线班组中被发现且无掩体的比例。不同机制会共同改变接敌顺序，各行差值不能相加。<a href="../work/approach/components.json">查看分兵种数据与变化区间</a></p></section>
<section><h2>AI 完整对局</h2>
<p>同一地图和种子互换出发侧，启用正常采购、空军、增援、占点与胜利条件。两列分差都从新版角度计算，正数表示新版领先。</p>
<div id="summary" class="summary"></div>
<div class="scroll"><table><thead><tr><th>批次</th><th>地图</th><th>种子</th><th>蓝方时分差</th><th>红方时分差</th><th>换边均差</th><th>新版获胜</th></tr></thead><tbody id="duels"></tbody></table></div>
<p>每两局共用一个种子，不能视为独立的两次抽样。调试局也保留在表内，避免只看表现最好的一轮。</p></section>
<p class="foot"><a href="../work/approach/coordination.mp4">新版录像</a>　<a href="../work/approach/before.mp4">原版录像</a>　<a href="../work/approach/roster.png">班组详情</a>　<a href="../work/approach/comparison.json">统计数据</a>　<a href="19-行军与掩护.md">说明与复测</a></p>
</main>
<script>
const data=[[RESULTS]];

const $=id=>document.getElementById(id);
const clips=[...document.querySelectorAll('video')];
const master=clips[1],other=clips[0],fps=25.5,limit=971;
let playing=false,frame=0,epoch=0,speed=1,raf=0;
const pad=x=>x.toFixed(1).padStart(4,'0');
const signed=(x,d=1)=>(x>0?'+':'')+x.toFixed(d);
function draw(n){
  frame=Math.max(0,Math.min(limit,n));
  $('scrub').value=frame;
  $('clock').value=pad(frame/fps)+' / 38.1 秒';
  const t=31+(frame+1)/6;
  $('caption').textContent=t<75?'先看公路两侧。各班沿同一条推进命令前进，注意前后距离和队形宽度。':
   t<88?'林缘出现接触，比较两边谁还在前压，谁开始停下观察。':
   t<117?'看林缘和麦田之间。青点还在移动时，留意哪些人脚下出现黄条和白点，随后换了谁。':
   t<130?'镜头转向公路南侧。车体和炮塔可以分别朝向不同方向。':
   t<159?'看公路旁的步战车。双黄条标明支援状态，白点表示近期实际开火。战车短暂停稳后会继续跟进。':
   '回看整条战线。双方独立结算了伤亡、弹药和占点，接触后局面会逐渐分开。';
}
function pause(){
  epoch++; playing=false; cancelAnimationFrame(raf); clips.forEach(v=>v.pause());
  $('play').textContent=frame>=limit?'重播':'播放';
}
function seek(n){
  pause();draw(n);for(const v of clips){v.currentTime=(frame+.25)/fps;v.playbackRate=speed}
  $('play').textContent=frame>=limit?'重播':'播放';
}
function advance(){
  if(!playing)return;
  draw(Math.floor(master.currentTime*fps+.0001));
  const diff=master.currentTime-other.currentTime;
  if(!other.seeking && Math.abs(diff)>.085){other.currentTime=master.currentTime;other.playbackRate=speed}
  else if(!other.seeking)other.playbackRate=speed*(1+Math.max(-.06,Math.min(.06,diff*.8)));
  if(master.ended || frame===limit){pause();draw(limit);return}
  raf=requestAnimationFrame(advance)
}
async function toggle(){
  if(playing){pause();return}
  if(frame===limit)seek(0);
  const id=++epoch;
  playing=true;$('play').textContent='暂停';
  try{
    for(const v of clips)v.playbackRate=speed;
    await Promise.all(clips.map(v=>v.play()));
    if(id===epoch)advance();
  }catch(err){
    if(id===epoch){pause();$('error').textContent='视频无法播放。请保持本页与 work/approach 的相对位置，或直接打开页尾的 MP4。'}
  }
}
for(const v of clips)v.addEventListener('error',()=>{$('error').textContent='找不到本地录像，请直接打开页尾的 MP4。'});
$('play').onclick=toggle;
$('scrub').oninput=e=>seek(+e.target.value);
$('restart').onclick=()=>seek(0);
$('slow').onclick=()=>{speed=speed===1?.5:1;clips.forEach(v=>v.playbackRate=speed);$('slow').setAttribute('aria-pressed',speed<1)};
function select(box,val){
  for (const b of box.querySelectorAll('button'))b.setAttribute('aria-pressed',String(b.dataset.val===val));
}
for(const b of $('modes').children)b.onclick=()=>{select($('modes'),b.dataset.val);$('footage').dataset.mode=b.dataset.val};
document.querySelectorAll('[data-tick]').forEach(b=>b.onclick=()=>seek(6*(+b.dataset.tick-31)-1));
document.addEventListener('keydown',e=>{
  if(e.ctrlKey||e.metaKey||e.altKey||e.target.matches('input,summary'))return;
  if(e.code==='Space'){e.preventDefault();toggle()}
  if(e.key==='ArrowLeft'||e.key==='ArrowRight'){e.preventDefault();seek(frame+(e.key==='ArrowLeft'?-1:1))}
});
document.addEventListener('visibilitychange',()=>{if(document.hidden)pause()});
draw(0);
function table(map){
  const s=data.fixed[map];
  $('pairCount').textContent='固定部署 · '+s.count+' 组';
  $('fixed').replaceChildren();
  for(const r of s.rows){
    const tr=document.createElement('tr');
    const units=r.unit==='%'?' 个百分点':'';
    const fmt=n=>(r.unit==='$'?'$':'')+n.toFixed(2)+(r.unit==='$'?'':r.unit);
    for (const [i,x] of [r.name,fmt(r.old),fmt(r.new),signed(r.delta,2)+units,signed(r.low,2)+' ～ '+signed(r.high,2)].entries()){
      const td=document.createElement('td');td.textContent=x;if(i===2)td.className='new';tr.append(td)
    }
    $('fixed').append(tr)
  }
  select($('maps'),map)
}
for(const [key,name] of Object.entries({all:'全部地图',...data.names})){
  const b=document.createElement('button');b.textContent=name;b.dataset.val=key;b.onclick=()=>table(key);$('maps').append(b)
}
table('all');
const hints={
  'group-roster':'选中群后看左下角。村西先遣群满编 10 个班组，当前 9 个在前线。缺的 1 个是 AK-74 步兵班。指向型号能查看年代、职责和编制人数。',
  'roster-mixed':'这张测试图里有 5 个 AK-74 步兵班。前线 2、待入 1、轮换 1、缺编 1。整班补购后，缺编转成待入，满编数不变。三代坦克分别计数。',
  'roster-aggregate':'框选或按 Shift 加选时，左下表合计所有选中群。型号超过 8 种可滚轮翻页，底部合计覆盖所有页。右侧购兵卡仍对应第一个选中的群。',
  'roster':'按住 C 指向一个班员。第 2 号机枪手在掩护，第 3 号观察，1、4、5 号正在机动。数字与左侧名单对应。',
  'probe':'机枪射程 500 米。瞄向 432 米外的开阔地，班组看得见，枪口也能直射，但机枪还在装填。',
  'probe-limits':'把鼠标移到树林后。班组名义视距有 990 米，视线已经被林地挡住。机枪下排先变红，再转为射程外的灰色。'
};
$('hint').textContent=hints['group-roster'];
for(const b of $('shots').children)b.onclick=()=>{
  const id=b.dataset.val;select($('shots'),id);
  $('hint').textContent=hints[id];
  $('example').alt=b.textContent;
  $('example').src=$('large').href='../work/approach/'+id+'.png';
};
$('guide').ontoggle=()=>{if($('guide').open)pause()};
if(data.components){
  const names={old:'调整前',all:'全部启用',no_bend:'关掉预测绕行',no_relay:'关掉班内交替',no_escort:'关掉战车支援',no_edge:'关掉到线调整',bend_only:'只开预测绕行',relay_only:'只开班内交替'};
  for(const [key,title] of Object.entries(names)){
    const stats=data.components[key],tr=document.createElement('tr');
    if(key==='all')tr.className='chosen';
    const values=['moving_with_fire_pct','member_cover_pct','walking_cover','uncovered'].map(k=>stats[k].toFixed(2)+'%');
    for(const x of [title,...values,'$'+stats.loss.toFixed(2)]){const td=document.createElement('td');td.textContent=x;tr.append(td)}
    $('components').append(tr);
  }
  $('isolated').hidden=false;
}
const matches=data.matches;
for(const q of matches){
  const tr=document.createElement('tr');
  for(const [i,x] of [q.stage,data.names[q.map],q.seed,signed(q.sides[0],0),signed(q.sides[1],0),signed(q.delta),q.wins+' / 2'].entries()){
    const td=document.createElement('td');td.textContent=x;
    if(i===5)td.className=q.delta>0?'better':(q.delta<0?'down':'');
    tr.append(td)
  }
  $('duels').append(tr)
}
const sum=k=>matches.reduce((a,r)=>a+r[k],0);
for(const [number,name] of [[sum('wins')+' / '+matches.length*2,'获胜局数'],[matches.filter(m=>m.delta>0).length+' / '+matches.length,'换边领先组数'],[signed(sum('delta')/matches.length),'平均胜利点差']]){
  const t=document.createElement('span');const b=document.createElement('strong');b.textContent=number;t.append(b,name);$('summary').append(t)
}
</script></html>
