'use strict'
// Save baseline captures in work/ingame/local/lodBase before iterating.
// Build an offline inspection page from two logs and unmodified PNGs.
const fs=require('fs'),path=require('path')
const root=path.resolve(__dirname,'../..')
const log=prefix=>{
 const s=fs.readFileSync(path.join(root,'work/pixels/logs',prefix+'-moscow_lod.log'),'utf8')
 if(!/LOD checks \d+ failures 0/.test(s))throw Error('Incomplete run '+prefix)
 return Object.fromEntries([...s.matchAll(/^LOD (\w+) ([\d.]+) house (\d+) trees (\d+) land (\d+) extra .*?3D\s+(\d+) TRI\s+(\d+) BATCH/gm)].map(m=>[m[1],m.slice(2).map(Number)]))
}
const [before,after]=process.argv.slice(2).map(log)
const src=(folder,id)=>'data:image/png;base64,'+fs.readFileSync(path.join(__dirname,'local',folder,'lod-'+id+'.png')).toString('base64')
const pairs=Object.entries({green2:'G 点',avenue2:'市中心',old:'老城',goods:'货场',green3:'G 点',green5:'G 点',green6:'G 点',district:'街区',city:'城区',map:'全图'}).map(([id,title])=>{
 const a=before[id],b=after[id]
 if(!a||!b||a[0]!==b[0])throw Error('Unmatched view '+id)
 return {title:title+'  '+a[0]+'×',a,b,old:src('lodBase',id),now:src('screens/3d/moscow',id)}
})
const html=`<!doctype html>
<html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>SMOG · 莫斯科缩放对照</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#0d171a;color:#eaf1ed;font:15px system-ui,"Microsoft YaHei",sans-serif}
main{max-width:1340px;padding:16px 20px 24px;margin:auto}header,nav,aside{display:flex;align-items:center;gap:10px;flex-wrap:wrap}header{justify-content:space-between}
h1{font-weight:550;font-size:22px;margin:0}small,footer{color:#a0b4b8;font-size:13px}nav{padding:14px 0;gap:5px}
button{padding:6px 10px;background:#192a30;color:#d6e4e5;border:1px solid #354950;cursor:pointer;border-radius:4px}
button[aria-pressed=true]{color:#0b2424;background:#91e5cc;border-color:#91e5cc}aside{font-variant-numeric:tabular-nums;margin-bottom:12px;justify-content:space-between}
strong{font-weight:550;color:#9ee7ce}section{aspect-ratio:13/9;position:relative;overflow:hidden;--split:50%;background:#071214;isolation:isolate}
img{position:absolute;inset:0;width:100%;user-select:none;pointer-events:none}#left{clip-path:inset(0 calc(100% - var(--split)) 0 0)}
input{position:absolute;inset:0;opacity:0;width:100%;height:100%;margin:0;cursor:ew-resize}
section:focus-within{outline:1px solid #8ecfc7}i{position:absolute;top:0;bottom:0;left:var(--split);width:2px;background:white;pointer-events:none}
i:after{content:'↔';position:absolute;top:50%;left:1px;transform:translate(-50%,-50%);border-radius:30px;padding:5px 8px;background:#ecfaf7;color:#1c3033;font:18px sans-serif}
em{position:absolute;top:12px;background:#081416d9;padding:5px 9px;font-style:normal;border-radius:4px}footer{margin-top:10px;line-height:1.7}
</style><main>
<header><h1>SMOG　莫斯科 · 细节层级对照</h1><small>拖动分隔线，或用方向键切换左右画面</small></header>
<nav></nav><aside aria-live="polite"></aside>
<section><img id="right" alt="调整后"><img id="left" alt="调整前"><i></i><em style="left:12px">调整前</em><em style="right:12px">调整后</em>
<input type="range" min="0" max="100" value="50" aria-label="调整前画面占比"></section>
<footer>相同机位与缩放倍率，固定在游戏时间 14 时。Godot 3D · Vulkan · 1300 × 900。三角面为场景各层的提交统计，不含阴影等额外绘制。界面和战争迷雾在开发截图中隐藏。</footer></main>
<script>
const pairs=${JSON.stringify(pairs)};
const get=q=>document.querySelector(q),num=n=>n.toLocaleString('en-US');
function show(i){
 const p=pairs[i];get('#left').src=p.old;get('#right').src=p.now;
 Array.from(get('nav').children).forEach((b,j)=>b.setAttribute('aria-pressed',i===j));
 const delta=100*(1-p.b[4]/p.a[4]);
 get('aside').innerHTML=['全景三角面','建筑三角面','树木三角面','绘制批次'].map((label,j)=>{
 const k=[4,1,2,5][j];return '<span>'+label+'　'+num(p.a[k])+' → <strong>'+num(p.b[k])+'</strong></span>'}).join('')+'<strong>'+(delta>=0?'减少 ':'增加 ')+Math.abs(delta).toFixed(1)+'%</strong>'
}
pairs.forEach((p,i)=>{let b=document.createElement('button');b.textContent=p.title;b.onclick=()=>show(i);get('nav').appendChild(b)});
get('input').oninput=e=>get('section').style.setProperty('--split',e.target.value+'%');show(0);
</script></html>`
fs.writeFileSync(path.join(root,'outputs/SMOG-Moscow-LOD.html'),html)
console.log('Views',pairs.length,'bytes',Buffer.byteLength(html))
