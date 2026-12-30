'use strict'
// A 1:1 contact sheet. The browser clips equal rectangles out of both
// archived executables' readbacks. No upscaling or colour corrections.
const {chromium}=require('playwright'),fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict')
const {pathToFileURL}=require('node:url')
const root=path.resolve(__dirname,'../..')
const dest=path.join(root,'outputs/地表细节')
const rows=[
 ['highway','货运干道',340,218],
 ['yard','维修车场',328,99],
 ['dirt','田间土路',280,202],
 ['river','渡口桥面',490,211],
 ['rough','风蚀山脊',546,253]
]
const read=(which,scene)=>path.join(root,'work/delivery/qa-'+which+'/ground/'+scene+'.png')
const cell=([key,title,left,top],which,i)=>{
 const src=pathToFileURL(read(which,key)).href
 const tag=which==='previous'?'<label>'+String(i+1).padStart(2,'0')+'　'+title+'</label>':''
 return '<div><img style="left:-'+left+'px;top:-'+top+'px;" src="'+src+'">'+tag+'</div>'
}
;(async()=>{
 const file=path.join(__dirname,'local/proof/plate.html')
 const html='<!doctype html><meta charset="utf-8"><style>'+
 'body{margin:0;background:#101719;color:#eaf0ec;padding:0 15px 15px;font:15px Microsoft YaHei UI, sans-serif}'+
 'header,section{display:grid;grid-template-columns:612px 612px;column-gap:6px;row-gap:6px}'+
 'header>span{display:flex;align-items:center;gap:18px;height:62px;letter-spacing:.06em}'+
 'b{font:900 22px Arial,sans-serif;color:#fbd889;letter-spacing:.09em}'+
 'strong{margin-left:auto;font-size:17px;letter-spacing:.1em;font-weight:500;margin-right:13px;color:#b7c6c5}'+
 'header span:nth-child(2){justify-content:space-between;color:#9aaea9;font:14px Consolas,Microsoft YaHei UI;padding-left:12px}'+
 'span:nth-child(2) strong{margin:0;color:#8cd2c0}div{position:relative;height:216px;overflow:hidden}'+
 'img{position:absolute;width:1280px;height:720px;max-width:none}'+
 'label{position:absolute;left:12px;top:11px;background:#0b1316e6;color:#e9ede7;font-weight:500;padding:4px 9px;border-radius:3px}'+
 '</style><header><span><b>SMOG</b>近景地表<strong>旧版</strong></span><span><strong>新版</strong>Windows　/　同机位实机截取　1∶1</span></header><section>'+
 rows.map((s,i)=>cell(s,'previous',i)+cell(s,'ground',i)).join('')+'</section>'
 fs.writeFileSync(file,html)
 const browser=await chromium.launch({channel:'msedge',headless:true})
 try{
  const page=await browser.newPage({viewport:{width:1260,height:1181},offline:true})
  await page.goto(pathToFileURL(file).href)
  assert(await page.evaluate(()=>[...document.images].every(i=>i.naturalWidth===1280)))
  await page.screenshot({path:path.join(dest,'近景对照.png')})
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
