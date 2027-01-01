'use strict';
// Build a project-local, offline review from the held-out match logs.
const fs=require('fs'),path=require('path'),crypto=require('crypto'),{pathToFileURL}=require('url');
const f=name=>path.join(__dirname,name);
const read=name=>JSON.parse(fs.readFileSync(f(name),'utf8'));
const project=path.resolve(__dirname,'../..');
const report=read('report.json'), rules=read('finals.json'), neutral=read('neutral-finals.json');
const gameFile=path.join(project,'godot/assets/air_policy.json');
const active=JSON.parse(fs.readFileSync(gameFile,'utf8'));
const sha=x=>crypto.createHash('sha256').update(x).digest('hex');
const fingerprint=sha(fs.readFileSync(gameFile)).slice(0,12);
if([rules.candidateHash,neutral.candidateHash,sha(JSON.stringify(active.economy,null,2)+'\n')].some(x=>x!==report.candidateHash))throw Error('incompatible results');
const episodes={
 long:{rules:rules.records,neutral:neutral.records},
 short:{rules:report.validation.records,neutral:report.ablation.records}};
const audit=fs.existsSync(f('audit.json'))?read('audit.json'):null;
if(audit&&audit.candidateHash===report.candidateHash){
 if(audit.replayed!==neutral.records.length||!audit.records.every(x=>x.checkpoints?.length))throw Error('incomplete audit');
 for(const [i,x] of audit.records.slice(0,audit.replayed).entries()){
  const {checkpoints,...row}=x;
  if(JSON.stringify(row)!==JSON.stringify(neutral.records[i]))throw Error('inconsistent audit '+i);
 }
 episodes.audit={neutral:audit.records};
}
const version=[active.economy.label,active.label,fingerprint].join('　·　').replace(/[<>&]/g,'');
const html=fs.readFileSync(f('review.tpl'),'utf8').replace('__REV__',()=>version).replace('__EPISODES__',JSON.stringify(episodes).replace(/</g,'\\u003c'));
const target=path.join(project,'outputs/空地经济回测.html');
fs.mkdirSync(path.dirname(target),{recursive:true});
fs.writeFileSync(target,html);
console.log('Built',target,Buffer.byteLength(html),'bytes');
async function check(){
 const {chromium}=require(process.env.NODE_PATH?'playwright':path.resolve(process.execPath,'../..','node_modules/playwright'));
 const browser=await chromium.launch({executablePath:'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',headless:true});
 try{
  const page=await browser.newPage({viewport:{width:1152,height:950}});
  const errors=[];
  page.on('pageerror',e=>errors.push(String(e)));
  await page.goto(pathToFileURL(target).href);
  await page.evaluate(()=>document.fonts.ready);
  await page.screenshot({path:f('overview.png')});
  let checked=0;
  for(const [stage,data] of Object.entries(episodes)) for(const [key,rows] of Object.entries(data)){
   await page.selectOption('#stage',stage);
   if(stage!=='audit')await page.selectOption('#opponent',key);
   for(const map of ['all','valley','basin','west','lake']){
    await page.selectOption('#map',map);
    for(const side of ['all','0','1']){
     await page.selectOption('#side',side);
     const included=rows.filter(x=>(side==='all'||x.side===+side)&&(map==='all'||map===x.map));
     if(!included.length)throw Error('missing input '+[stage,key,map,side]);
     const expected=(included.reduce((n,x)=>n+x.stats[x.side].vp-x.stats[1-x.side].vp,0)/included.length);
     if(stage==='audit'){
      const change=await page.locator('#clock tr').evaluateAll(tr=>tr.map(row=>[row.cells[1].textContent,row.cells[3].textContent]));
      if(change.length!==5)throw Error('missing audit checkpoints');
      for(const [k,tick] of [1500,3000,4500,6000,0].entries())for(const [col,field] of ['vp','replacements'].entries()){
       let delta=0;
       for(const x of included){
        const entry=x.checkpoints.find(y=>y.ticks===tick)||x.checkpoints.at(-1);
        delta+=entry.sides[x.side][field]-entry.sides[1-x.side][field];
       }
       if(Math.abs(Number(change[k][col].replaceAll(',',''))-delta/included.length)>.0051)throw Error('trace mismatch');
      }
     }
     checked++;
     const got=await page.evaluate(()=>({msg:document.getElementById('outcome').textContent,count:document.querySelectorAll('#games tr').length,missing:/NaN|undefined/.test(document.body.textContent)}));
     if(!got.msg.includes(Math.abs(expected).toLocaleString('zh-CN',{minimumFractionDigits:2,maximumFractionDigits:2}))||got.count!==included.length||got.missing)throw Error(JSON.stringify({got,expected}));
    }
   }
  }
  for(const width of [1024,1440]){
    await page.setViewportSize({width,height:850});
    const size=await page.evaluate(()=>[document.documentElement.scrollWidth,document.documentElement.clientWidth]);
    if(size[0]>size[1])throw Error('layout overflow '+size)
  }
  if(errors.length)throw Error(errors.join('\n'));
  console.log(checked,'score views, desktop layout, no script errors')
 } finally {await browser.close()}
}
if(process.argv.includes('--check'))check().catch(e=>{console.error(e);process.exitCode=1});
