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
for(let m of md.matchAll(/\]\(([^)]+)\)/g)){
 const link=m[1];if(link.startsWith('#')){if(!names.includes(link.slice(1)))throw Error(link)}else check(link)
}
const index=i=>String(i+1).padStart(2,'0');
const nav=names.map((n,i)=>'<a href="#s'+i+'"><b>'+index(i)+'</b>'+n+'</a>').join('');
const sections=items.map((t,i)=>{
 let html=marked.parse(t.slice(t.indexOf('\n')))
 .replace(/<a href="([^"]+)">([\s\S]*?)<\/a>/g,(_,rel,label)=>{
 const key=check(rel);
 return '<button class="src" type="button" title="'+key+'" data-path="'+key+'">'+label+'</button>'})
 .replace(/<p><img src="([^"]+)" alt="([^"]*)"><\/p>/g,(_,rel,label)=>{
 let img=fs.readFileSync(p.join(root,check(rel))).toString('base64');
 return '<figure><button class="shot" aria-label="放大截图"><img src="data:image/png;base64,'+img+'" alt="'+label+'"></button><figcaption>'+label+' · 点击放大</figcaption></figure>'})
 .replace(/<table>/g,'<div class="grid" tabindex="0"><table>').replace(/<\/table>/g,'</table></div>');
 const tag=['导读','已实现','已实现','已实现','已核对','建议顺序','规划中','构想','搁置','工程','实测','存档'][i];
 return '<section id="s'+i+'" class="'+(i>=5&&i<=7?'future':i===8?'parked':'')+'"><h2><span>'+index(i)+'</span>'+names[i]+'<em>'+tag+'</em></h2>'+html+'</section>';
}).join('');
let html=fs.readFileSync(p.join(__dirname,'reader.html'),'utf8').replace('@@nav',()=>nav).replace('@@summary',()=>marked.parse(intro.trim().split('\n\n')[2])).replace('@@meta',()=>marked.parse(intro.trim().split('\n\n')[1])).replace('@@body',()=>sections);
if(/<img src="(?!data:)|<a href="(?!#)/.test(html))throw Error('unembedded asset');
fs.mkdirSync(dir,{recursive:true});
fs.writeFileSync(p.join(dir,'SMOG.html'),html);console.log(refs.size+' local paths verified · '+names.length+' sections · '+Buffer.byteLength(html)+' bytes');
})().catch(err=>{console.error(err);process.exitCode=1});
