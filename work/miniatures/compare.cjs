'use strict';
// Compare the old and new simulation with identical AI weights and inputs.
// Only the presentation-only pose, timing and muzzle attachments are omitted.
const fs=require('node:fs'),path=require('node:path'),{spawn}=require('node:child_process');
const here=__dirname,root=path.resolve(here,'../..'),game=path.join(root,'godot');
const engine=process.env.GODOT || path.join(root,'work/engine/Godot_v4.5.1-stable_win64_console.exe');
const prior=path.join(here,'regression');
fs.mkdirSync(path.join(prior,'sim'),{recursive:true});
fs.mkdirSync(path.join(prior,'assets'),{recursive:true});
fs.writeFileSync(path.join(prior,'project.godot'),'config_version=5\n');
for(const name of fs.readdirSync(path.join(game,'sim')).filter(n=>n.endsWith('.gd'))){
 const src=['battle.gd','personnel.gd','weapons.gd','session.gd'].includes(name)?path.join(here,'before',name):path.join(game,'sim',name);
 fs.copyFileSync(src,path.join(prior,'sim',name))
}
for(const name of fs.readdirSync(path.join(game,'assets')).filter(n=>n.endsWith('.json'))){
 fs.copyFileSync(path.join(game,'assets',name),path.join(prior,'assets',name))
}
function trace(project,tag,seed,ticks){
 const which=project===prior?'old':'new';
 const map=tag==='valley'?tag:path.join(game,'assets/winter',tag,'map.json');
 const log=path.join(prior,tag+'-'+which+'.log');
 const args=['--headless','--path',project,'--log-file',log,'--script',path.join(here,'sim_trace.gd'),'--',map,String(seed),String(ticks)];
 return new Promise((resolve,reject)=>{
  const p=spawn(engine,args,{windowsHide:true,env:{...process.env,APPDATA:path.join(root,'work/migration/profile')}});
  let s='';p.stdout.on('data',b=>s+=b);p.stderr.on('data',b=>s+=b);
  p.on('error',reject);
  p.on('close',code=>{
   const data=s.match(/^TRACE (.*)$/m);
   if(code||!data||s.includes('ERROR:'))return reject(new Error(s.slice(-540)));
   resolve(JSON.parse(data[1]))
  })
 })
}
async function verify(tag,i){
 const seed=74219+i*109,ticks=800;
 const [before,after]=await Promise.all([prior,game].map(dir=>trace(dir,tag,seed,ticks)));
 const match=before.state===after.state&&after.ticks===ticks&&after.shots>0;
 console.log(tag,match,after.ticks,after.scores,after.shots);
 return {tag,match,before,after}
}
(async()=>{
 const report=[];
 for(const [i,tag] of ['valley','basin','lake','west'].entries())report.push(await verify(tag,i));
 fs.writeFileSync(path.join(here,'verification.json'),JSON.stringify(report,null,2)+'\n');
 if(!report.every(r=>r.match))process.exitCode=1
})().catch(e=>{console.error(e);process.exitCode=1})
