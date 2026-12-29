<!doctype html>
<html lang="zh-CN">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>河谷前线 · 经济策略换边回测</title>
<style>
@font-face{font-family:Field;src:url('../work/v46/fusion/fusion-pixel-12px-monospaced-zh_hans.ttf.woff2') format('woff2');font-display:swap}
:root{color-scheme:dark;--base:#040f16;--panel:#081d28;--text:#d7f4fc;--soft:#99bdcc;--line:#2d5262;--track:#153440;--gold:#ffcb72;--sky:#76ddea;--green:#81e6b2;--red:#ff9786}
*{box-sizing:border-box}body{background:var(--base);color:var(--text);margin:0;font:16px/1.45 Field,monospace;font-variant-numeric:tabular-nums}
main{max-width:1140px;margin:0 auto;padding:28px 24px 48px}header,.row,.controls,section>div{display:flex;align-items:center;justify-content:space-between;gap:14px;flex-wrap:wrap}
header{border-bottom:2px solid var(--sky);padding-bottom:12px}h1,h2,p{margin:0;font-weight:400}h1{font-size:24px;color:var(--sky)}h2{font-size:18px;margin-bottom:10px}
small,caption,.sub,footer{color:var(--soft);font-size:14px}select{display:block;width:100%;border:1px solid var(--line);color:var(--text);background:var(--panel);padding:8px;font:inherit;border-radius:0}
.controls{margin:22px 0;align-items:flex-end}.controls label{flex:1;min-width:148px;color:var(--soft);display:grid;gap:5px}
#outcome{color:var(--gold);font-size:21px}#result{margin-bottom:18px}
.grid{display:grid;grid-template-columns:1fr 1fr;gap:20px}
section{border:1px solid var(--line);background:var(--panel);padding:17px 18px 18px}
section>div{margin-top:14px}section span,.label{color:var(--soft)}
.strip{display:flex;height:16px;background:var(--track);gap:0;flex-wrap:nowrap;margin:6px 0 8px}
.strip i{height:100%;display:block}.a{background:var(--sky)}.b{background:var(--gold)}.c{background:var(--green)}
.legend{display:grid;grid-template-columns:repeat(3,1fr);gap:9px;margin:0 0 22px}
.legend:last-child{margin-bottom:0}.legend b{font-weight:400}.legend i{display:inline-block;width:9px;height:9px;margin-right:6px}
.report{margin-top:24px}summary{cursor:pointer;color:var(--sky)}.wrap{overflow:auto}
table{width:100%;border-collapse:collapse;font:inherit;font-size:15px;white-space:nowrap}
th,td{padding:8px 9px;text-align:right;border-bottom:1px solid var(--line);font-weight:400}
th{color:var(--soft)}td:first-child,th:first-child{text-align:left}td:nth-child(2){color:var(--sky)}
tfoot{color:var(--gold)}caption{text-align:left;margin:12px 0 6px}tbody tr:hover{background:var(--track)}
td.green,.green{color:var(--green)}td.red,.red{color:var(--red)}#notes{margin:9px 0 21px;line-height:1.65}#clock tr:last-child{background:var(--panel)}select:disabled{opacity:1;color:var(--soft)}
footer{margin-top:18px;line-height:1.75}a{color:var(--sky)}.stats{margin-top:16px}hr{border:none;border-top:1px solid var(--line);margin:22px 0}
@media(max-width:770px){.grid{grid-template-columns:1fr}main{padding:16px 12px}h1{font-size:21px}section{padding:12px}.controls{gap:10px}.controls label{min-width:130px}.legend{font-size:14px}}
@media(pointer:coarse){select{min-height:44px}}
</style>
<main id="review">
<header><h1>河谷前线　/　经济策略回测</h1><small>__REV__</small></header>
<div class="controls">
<label>样本<select id="stage"><option value="audit">分时复盘</option><option value="long">完整对局</option><option value="short">留出短局</option></select></label>
<label>对手<select id="opponent"><option value="rules">固定预算规则</option><option value="neutral">同权限中性参数</option></select></label>
<label>地图<select id="map"><option value="all">全部战场</option><option value="valley">旷野平原</option><option value="basin">霜脊盆地</option><option value="west">西城街垒</option><option value="lake">东湖林线</option></select></label>
<label>网络方出生边<select id="side"><option value="all">蓝红双方</option><option value="0">仅蓝方</option><option value="1">仅红方</option></select></label>
</div>
<div class="row" id="result" aria-live="polite"><span id="outcome"></span><span class="sub" id="note"></span></div>
<div class="wrap" id="stages" hidden>
<table><caption>经济网络减去同权限对手，开局至该时刻的每场平均差额。支出和余额以美元计。</caption>
<thead><tr><th>游戏时间</th><th>胜利点差</th><th>地面增编</th><th>整班重建</th><th>维修补员</th><th>购机补机</th><th>余额</th><th>在场战力差</th></tr></thead>
<tbody id="clock"></tbody></table>
</div>
<p class="sub" id="notes" hidden>每图使用两个种子，含首次对照。已结束的场次沿用终局值。支出为正表示经济网络花费更多。</p>
<div class="grid" id="pair"></div>
<div class="wrap stats">
<table><caption>所选对局每场平均值</caption><thead><tr><th>指标</th><th>经济网络</th><th id="opposing"></th><th>差额</th></tr></thead><tbody id="metrics"></tbody></table>
</div>
<div class="report">
<h2>逐场比分</h2>
<div class="wrap"><table><thead><tr><th>地图与种子</th><th>网络方</th><th>时长</th><th>起始资金</th><th>收入倍率</th><th>网络方胜利点</th><th>对手胜利点</th><th>净分</th></tr></thead><tbody id="games"></tbody></table></div>
</div>
<footer>双方使用相同的陆军网络、空域策略、地图和收入倍率。整局按胜利条件判定，短局只比较结束时的局面。正差额表示网络方更高。<br>支出包含实付的地面增编、整班重建与维护、固定翼购机与补机。年代比例按登记过的地面班组数计算，含武直和受损开局的预置编制，不重复计算补损。<br>完整对局每图选一个种子，分时复盘每图两个种子。每个种子都换边一次。可在 <a href="16-经济策略与换边回测.md">训练记录</a> 查看评分规则。</footer>
</main>
<script type="application/json" id="records">__EPISODES__</script>
<script>
'use strict'
const el=id=>document.getElementById(id), records=JSON.parse(el('records').textContent)
const num=(x,n=1)=>x.toLocaleString('zh-CN',{minimumFractionDigits:n,maximumFractionDigits:n})
const diff=(x,n=1)=>(x>0?'+':'')+num(x,n)
const mean=arr=>arr.reduce((s,v)=>s+v,0)/arr.length
function stripe(label,titles,values,currency){
 const total=values.reduce((s,v)=>s+v,0)
 const marks=values.map((v,i)=>'<i class="'+'abc'[i]+'" style="width:'+(100*v/Math.max(.01,total))+'%"></i>').join('')
 const details=titles.map((title,i)=>'<div><i class="'+'abc'[i]+'"></i><span>'+title+'</span><br><b>'+(currency?'$'+num(values[i],0):num(100*values[i]/Math.max(.01,total))+'%')+'</b></div>').join('')
 return '<div><span>'+label+'</span>'+(currency?'$'+num(total,0):num(total)+' 班')+'</div><div class="strip" aria-hidden="true">'+marks+'</div><div class="legend">'+details+'</div>'
}
function paint(){
 const long=el('stage').value!=='short',op=el('opponent'),team=el('side').value,stage=el('map').value
 const audit=el('stage').value==='audit'
 op.disabled=audit
 if(audit)op.value='neutral'
 const rival=op.selectedOptions[0].text
 const rows=records[el('stage').value][op.value].filter(x=>(stage==='all'||stage===x.map)&&(team==='all'||Number(team)===x.side))
 el('stages').hidden=el('notes').hidden=!audit
 el('clock').innerHTML=audit?[1500,3000,4500,6000,0].map(tick=>{
  const data=rows.map(x=>{
   const snap=tick?x.checkpoints.find(p=>p.ticks===tick)||x.checkpoints.at(-1):x.checkpoints.at(-1)
   return [snap.sides[x.side],snap.sides[1-x.side]]
  })
  const entries=['vp','land','replacements','upkeep','air','cash','ready'].map((k,j)=>{
   const delta=mean(data.map(x=>x[0][k]-x[1][k]))
   const cl=(j===0||j===6)?delta>0?'green':delta<0?'red':'':''
   return '<td class="'+cl+'">'+diff(delta,2)+'</td>'
  })
  return '<tr><td>'+(tick?tick/300+' 分钟':'终局')+'</td>'+entries.join('')+'</tr>'
 }).join(''):''
 const series=[0,1].map(k=>rows.map(x=>x.stats[k===0?x.side:1-x.side]))
 const calc=(k,key)=>mean(series[k].map(r=>r[key]))
 const margin=calc(0,'vp')-calc(1,'vp')
 const won=rows.filter(r=>r.winner===r.side).length
 const lead=rows.filter(r=>r.stats[r.side].vp>r.stats[1-r.side].vp).length
 el('outcome').textContent=(long?won+' 胜　'+(rows.length-won)+' 负':'胜利点领先 '+lead+' / '+rows.length+' 场')+'　平均净分 '+diff(margin,2)
 el('note').textContent=rows.length+' 场　·　'+(team==='all'?rows.length/2+' 组换边':'单边样本')+'　·　最大对账差额 $'+num(Math.max(...rows.flatMap(x=>x.stats.map(s=>s.ledger))),2)
 el('pair').innerHTML=series.map((data,k)=>'<section><h2>'+(k?rival:'经济网络')+'</h2>'+
  stripe('每场平均支出',['地面增编','补损维护','空军与补机'],['land','service','air'].map(key=>calc(k,key)),true)+
  stripe('地面编制年代',['70s','80s','90s'],[0,1,2].map(i=>mean(data.map(s=>s.eras[i]))),false)+'</section>').join('')
 el('opposing').textContent=rival
 el('metrics').innerHTML=[['胜利点','vp'],['结束时计分据点','held'],['在场有效战力','ready'],['战损价值 / 美元','loss'],['补损积压 / 美元','due'],['出动架次','launched'],['近援命中次数','assist'],['损失飞机','lost'],['轮换归队','rotated'],['期末余额 / 美元','cash']].map(([title,key])=>'<tr><td>'+title+'</td><td>'+num(calc(0,key))+'</td><td>'+num(calc(1,key))+'</td><td>'+diff(calc(0,key)-calc(1,key))+'</td></tr>').join('')
 el('games').innerHTML=rows.map(x=>{
  const a=x.stats[x.side].vp,b=x.stats[1-x.side].vp
  const map=el('map').querySelector('option[value="'+x.map+'"]').textContent
  const duration=Math.floor(x.tick/300)+':'+String(Math.floor(x.tick/5)%60).padStart(2,'0')
  return '<tr><td>'+map+'　'+x.seed+(x.damaged?' · 受损':'')+'</td><td>'+['蓝','红'][x.side]+'</td><td>'+duration+'</td><td>$'+x.cash+'</td><td>'+x.income+'×</td><td>'+a+'</td><td>'+b+'</td><td class="'+(a>b?'green':a<b?'red':'')+'">'+diff(a-b,0)+'</td></tr>'
 }).join('')
}
if(!records.audit){el('stage').querySelector('option[value="audit"]').remove();el('stage').value='long'}
for(const control of document.querySelectorAll('select'))control.addEventListener('change',paint)
paint()
</script>
</html>
