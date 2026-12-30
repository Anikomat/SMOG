// From the workspace root: node work/handoff/build.cjs (requires marked).
const fs=require('node:fs'),p=require('node:path'),{pathToFileURL}=require('node:url');
const root=p.resolve(__dirname,'../..'), src=p.join(root,'docs/00-SMOG设计与交接.md'),dir=p.join(root,'outputs/交接');
let refs=new Set();
function check(rel) {
 const full=p.resolve(p.dirname(src),decodeURIComponent(rel)), key=p.relative(root,full).replaceAll('\\','/');
 if(key.startsWith('..')||!fs.existsSync(full))throw Error('Missing '+key);
 refs.add(key);return key;
}
(async()=>{
const {marked}=await import(pathToFileURL(require.resolve('marked')).href);
const md=fs.readFileSync(src,'utf8').replace(/\r/g,'');
const [intro,...items]=md.split(/^## /m), names=items.map(t=>t.split('\n')[0]);
if(!intro.startsWith('# SMOG\n')||names.length!==12)throw Error('Update document index');
const readings=new Map([['28-持续战斗群与编制训练.md',1],['29-街区与战损.md',2],['30-近景地表.md',3],['27-指挥权与兵力再生.md',9]]);
let body=md;
for(const [topic,position] of readings){
 const source=fs.readFileSync(p.resolve(p.dirname(src),topic),'utf8').replace(/\r/g,'');
 if(!source.startsWith('# '))throw Error('Missing topic title '+topic);
 const study=source.slice(2);
 items.splice(position,0,study);
 names.splice(position,0,study.split('\n')[0]);
 body+='\n'+source;
}
for(let m of body.matchAll(/\]\(([^)]+)\)/g)){
 if(m[1].startsWith('https://'))continue;
 const link=m[1];if(link.startsWith('#')){if(!names.includes(link.slice(1)))throw Error(link)}else check(link)
}
const evidence=JSON.parse(fs.readFileSync(p.join(root,'work/ingame/validation.json'),'utf8'));
const maps=JSON.parse(fs.readFileSync(p.join(root,'godot/assets/battlefields.json'),'utf8'));
const visual=require('./formation.cjs')(evidence,maps);
const fieldbook=require('./street.cjs')(root,check);
const index=i=>String(i+1).padStart(2,'0');
const nav=names.map((n,i)=>'<a href="#s'+i+'"><b>'+index(i)+'</b>'+n+'</a>').join('');
const sections=items.map((t,i)=>{
 let html=marked.parse(t.slice(t.indexOf('\n')))
 .replace(/<a href="([^"]+)">([\s\S]*?)<\/a>/g,(_,rel,label)=>{
 if(rel.startsWith('https://'))return '<a class="citation" rel="noopener noreferrer" target="_blank" href="'+rel+'">'+label+' ↗</a>';
 const at=readings.get(decodeURIComponent(rel));
 if(at!==undefined)return '<a class="citation" href="#s'+at+'">'+label+'</a>';
 if(decodeURIComponent(rel)===p.basename(src))return '<a class="citation" href="#top">'+label+'</a>';
 const key=check(rel);
 return '<button class="src" type="button" title="'+key+'" data-path="'+key+'">'+label+'</button>'})
 .replace(/<p><img src="([^"]+)" alt="([^"]*)"><\/p>/g,(_,rel,label)=>{
 let img=fs.readFileSync(p.join(root,check(rel))).toString('base64');
 return '<figure><button class="shot" aria-label="放大截图"><img src="data:image/png;base64,'+img+'" alt="'+label+'"></button><figcaption>'+label+' · 点击放大</figcaption></figure>'})
 .replace('<!-- formation-comparison -->',()=>visual)
 .replace('<!-- damage-stages -->',()=>fieldbook.garage)
 .replace('<!-- casualty-sequence -->',()=>fieldbook.motion)
 .replace(/<table>/g,'<div class="grid" tabindex="0"><table>').replace(/<\/table>/g,'</table></div>');
 const tag=['导读','编制实测','局内实测','画面实测','已实现','已实现','已实现','已核对','建议顺序','先前研究','规划中','构想','搁置','工程','实测','存档'][i];
 return '<section id="s'+i+'" class="'+([8,10,11].includes(i)?'future':i===12?'parked':'')+'"><h2><span>'+index(i)+'</span>'+names[i]+'<em>'+tag+'</em></h2>'+html+'</section>';
}).join('');
let html=fs.readFileSync(p.join(__dirname,'reader.html'),'utf8').replace('@@nav',()=>nav).replace('@@summary',()=>marked.parse(intro.trim().split('\n\n')[2])).replace('@@meta',()=>marked.parse(intro.trim().split('\n\n')[1])).replace('@@body',()=>sections);
if(/<img src="(?!data:)|<a href="(?!#)/.test(html))throw Error('unembedded asset');
fs.mkdirSync(dir,{recursive:true});
fs.writeFileSync(p.join(dir,'SMOG.html'),html);console.log(refs.size+' local paths verified · '+names.length+' sections · '+Buffer.byteLength(html)+' bytes');
})().catch(err=>{console.error(err);process.exitCode=1});
