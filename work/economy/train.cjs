'use strict';
// One bounded CPU experiment. No scheduler, wallet or alternative battle model.
// node work/economy/train.cjs trains into next/. Review with --next --finals,
// --next --finals-neutral and --next --finals-live. Only --publish may install.
const fs=require('fs'),path=require('path'),crypto=require('crypto'),{spawn}=require('child_process');
const root=path.resolve(__dirname,'../..'),res=path.join(root,'godot');
const tempo=process.argv.includes('--tempo');
const args=process.argv.slice(2).filter(x=>x!=='--tempo');
if(tempo&&args.includes('--publish'))throw Error('tempo runs are staged for joint review');
const modes=['--verify','--retest','--audit','--sides','--finals','--finals-neutral','--finals-live','--publish','--check','--smoke'];
if(args.some(x=>x!=='--next'&&!modes.includes(x))||args.filter(x=>modes.includes(x)).length>1)throw Error('choose one economic experiment mode');
const upcoming=args.includes('--next')||!args.length||args.some(x=>['--finals-live','--publish','--check','--smoke'].includes(x));
if(upcoming&&args.some(x=>['--verify','--retest','--audit','--sides'].includes(x)))throw Error('live verification uses the installed policy');
const folder=tempo?path.join(root,'work/tempo/economy'):upcoming?path.join(__dirname,args.includes('--smoke')?'smoke-run':'next'):__dirname;
const dir=path.join(folder,'run');
const exe=path.join(root,'work/engine/Godot_v4.5.1-stable_win64_console.exe');
const live=path.join(res,'assets/air_policy.json'), army=path.join(res,'assets/validated_ai.json');
const read=p=>JSON.parse(fs.readFileSync(p,'utf8'));
const encode=data=>JSON.stringify(data,null,2)+'\n';
const save=(p,data)=>fs.writeFileSync(p,encode(data));
const sha=bytes=>crypto.createHash('sha256').update(bytes).digest('hex');
const air=()=>{const {economy,...a}=read(live);return sha(encode(a))};
const land=()=>sha(fs.readFileSync(army));
const stamp=()=>sha(fs.readFileSync(live));
const snapshot={air:air(),land:land(),parent:stamp()};
const file=name=>path.join(folder,name+'.json');
const progress=path.join(dir,'progress.json'),frozen=path.join(dir,'candidate.json');
const size=476,pool=tempo?6:8,generations=tempo?3:5,workers=tempo?6:8;
const seed=tempo?637120:391016;
let state=seed;
function random(){state=(Math.imul(1664525,state)+1013904223)>>>0;return (state+.5)/4294967296}
const gaussian=()=>Math.sqrt(-2*Math.log(random()))*Math.cos(Math.PI*2*random());
const round=x=>Math.round(1e4*x)/1e4;
const mean=a=>a.reduce((x,y)=>x+y,0)/a.length;
const neutral=Array(size).fill(0);
const schema='procurement-1', shape=[24,12,8,8];
fs.mkdirSync(dir,{recursive:true});
function worker(jobs,i){
 const tmp=path.join(dir,'batch'+i), source=tmp+'.json',out=tmp+'.result.json',log=tmp+'.log';
 save(source,jobs);save(out,[]);
 return new Promise((resolve,reject)=>{
  const child=spawn(exe,['--headless','--path',res,'--log-file',log,'--script','tests/economy_arena.gd','--',source,out],
   {cwd:root,windowsHide:true,env:{...process.env,APPDATA:path.join(root,'work/migration/profile')}});
  let msg='';
  for(const stream of [child.stdout,child.stderr])stream.on('data',x=>msg=(msg+x).slice(-4000));
  child.on('error',reject);
  child.on('close',code=>{
   try{
    if(code||/SCRIPT ERROR|ERROR:|FAIL/.test(msg))throw Error(msg);
    const rows=read(out);
    if(rows.length!==jobs.length)throw Error('worker length '+i);
    for(let k=0;k<rows.length;k++){
     const row=rows[k], job=jobs[k];
     if(row.seed!==job.seed||row.tick!==job.ticks&&row.winner<0||row.minCash<0||
       !row.stats.every((s,t)=>Number.isFinite(s.quality)&&s.ledger<=.01&&(s.calls>0)===(job[t?'red':'blue'].length>0)))
      throw Error('worker validation '+JSON.stringify(row));
    }
    save(source,[]);
    resolve(rows);
   }catch(e){reject(e)}
  });
 });
}
function summary(matches,side){
 const rows=matches.map(r=>r.stats[side(r)]);
 const fields=['quality','vp','held','land','air','service','cash','loss','ready','due','calls','wait','aa','helos','bought','launched','strikes','lost','assist','rotated','support','sam','shots'];
 const stats=Object.fromEntries(fields.map(k=>[k,round(mean(rows.map(r=>r[k])))]));
 stats.eras=[0,1,2].map(k=>round(mean(rows.map(r=>r.eras[k]))));
 return stats
}
function rate(records){
 let pairs=[],points=[];
 for(let i=0;i<records.length;i+=2){
  const a=records[i],b=records[i+1];
  const metric=k=>round((a.stats[0][k]-a.stats[1][k]+b.stats[1][k]-b.stats[0][k])*.5);
  pairs.push(metric('quality'));points.push(metric('vp'))
 }
 const wins=pairs.filter(n=>n>0).length;
 const vpWins=points.filter(n=>n>0).length;
 const margin=round(mean(pairs)),vp=round(mean(points));
 // Limit the influence of single outlier engagements during selection.
 const fitness=round(mean(pairs.map(d=>Math.tanh(d/26)*24))+.20*vp+2.*wins/pairs.length);
 return {margin,vp,wins,vpWins,pairs,points,fitness,episodes:records.length,
  candidate:summary(records,r=>r.side),baseline:summary(records,r=>1-r.side),
  minCash:Math.min(...records.map(r=>r.minCash)),maxLedgerError:Math.max(...records.flatMap(r=>r.stats.map(x=>x.ledger))),records}
}
async function compare(candidates,opponent,arenas){
 const jobs=[];
 for(let k=0;k<candidates.length;k++)for(const [i,spec] of arenas.entries())for(let side=0;side<2;side++){
  const one=candidates[k],other=typeof opponent==='function'?opponent(i):opponent;
  jobs.push({...spec,k,side,blue:side?other:one,red:side?one:other})
 }
 const n=Math.min(workers,jobs.length);
 // Rotate worker indices between candidates for a mix of large/small maps.
 const slots=Array.from({length:n},()=>[]);
 jobs.forEach((job,i)=>{const index=tempo?(i+2*job.k)%n:(i+Math.floor(i/n)*3)%n;job.seq=i;slots[index].push(job)});
 const flat=Array(jobs.length);
 await Promise.all(slots.map(async(slot,i)=>{
  const batch=await worker(slot,i);
  slot.forEach((job,j)=>{
   flat[job.seq]={...batch[j],side:job.side,k:job.k,map:job.map,small:job.small,damaged:job.damaged,income:job.income,cash:job.cash,ticks:job.ticks}
  })
 }));
 return candidates.map((weights,k)=>({weights,...rate(flat.filter(r=>r.k===k))}))
}
const game=(map,seed,cash,income,small,damaged,ticks)=>({map,seed,cash,income,small,damaged,ticks});
function training(g){
 const s=13081+g*1067+(tempo?4400000:0);
 const a=g%2?'valley':'basin', b=g%2?'basin':'valley';
 return [game(a,s+1,660+g*65,.86,true,false,425),game(b,s+2,1350+35*g,tempo ? .75 : 1.35,true,false,450),
  game(b,s+3,520+g*47,1.16,true,true,400),game(a,s+4,1060,1.,false,true,450),
  game(b,s+5,1930+50*g,1.,false,false,575),
  // Force a later decision after replacement charges and air losses.
  game(a,s+6,1020+g*80,tempo ? [1,.75,.75][g] : 1.+.1*(g%3),true,g%2===0,(tempo?[1550,3000,4500]:[1550,3000,1550,4500,1550])[g])]
}
function scenarios(test,n){
 const maps=test?['west','lake','valley','basin']:['valley','basin'];
 return Array.from({length:n},(_,j)=>{
  const c=j%5;
  return game(maps[j%maps.length],(test?194267:76778)+j*1287+(tempo?4400000:0),[650,1110,1770,890,2160][c],
   (tempo?[.75,1.,1.25,.75,(j%2 ? .75 : 1.)]:[.8,1.,1.45,1.2,1.])[c],c===0||c===2||c===3,c===1||c===3,
   (test?[500,600,550,475,750]:[425,450,450,425,575])[c])
 })
}
function compact(x){return {margin:x.margin,vp:x.vp,wins:x.wins,n:x.pairs.length,fitness:x.fitness}}
function checkFrozen(){
 if(snapshot.air!==air()||snapshot.land!==land()||snapshot.parent!==stamp())throw Error('frozen policy changed');
}
function cfg(weights){
 const version=Number((read(live).economy?.label||'').split(' ')[1]||0)+1;
 return {schema,label:'Economy '+String(version).padStart(2,'0'),shape,objective:'paired-economy-1',weights:weights.map(x=>Number(x.toFixed(7)))}
}
async function train(){
 const start=Date.now(), report={schema,shape,seed,workers,...snapshot,started:new Date().toISOString(),rounds:[]};
 const elapsed=()=>round((Date.now()-start)/1000);
 const incumbent=read(live).economy?.weights||[];
 let center=incumbent.length?incumbent:Array.from({length:size},(_,i)=>gaussian()*(i<300?.235:.315));
 const hall=[];
 let rival=incumbent;
 for(let g=0;g<generations;g++){
  const sigma=tempo ? .12-.025*g : .18-.022*g;
  const candidates=[];
  for(let i=0;i<pool/2;i++){
   const delta=center.map((x,j)=>gaussian()*sigma*(j<300?.78:j<404?1.:1.55));
   for(const sign of [1,-1]) candidates.push(center.map((x,j)=>Math.min(2.8,Math.max(-2.8,x+sign*delta[j]))))
  }
  const fixtures=training(g);
  const results=(await compare(candidates,i=>i===1||i===4?incumbent:i===0?neutral:rival,fixtures)).sort((a,b)=>b.fitness-a.fitness);
  rival=results[0].weights;
  hall.push(rival);
  center=center.map((x,j)=>.13*x+.50*rival[j]+.25*results[1].weights[j]+.12*results[2].weights[j]);
  report.rounds.push({generation:g+1,fixtures,fitness:results.map(compact),elapsed:elapsed()});
  save(progress,report);
  console.log('economy generation',g+1,'games',(g+1)*pool*fixtures.length*2,'best',compact(results[0]),'seconds',elapsed());
 }
 hall.push(center);
 const tune=[...scenarios(false,10),game('valley',tempo?4496401:96401,1240,tempo?1:1.2,true,true,1650)];
 const selection=(await compare(hall,i=>i%3===1?neutral:incumbent,tune)).sort((a,b)=>b.fitness-a.fitness);
 report.selection={tune,ranking:selection.map(compact)};
 report.training=report.rounds.reduce((n,r)=>n+r.fixtures.length*pool*2,0);
 report.tuning=tune.length*2*hall.length;
 const chosen=cfg(selection[0].weights);
 save(frozen,chosen);
 report.candidateHash=sha(encode(chosen));
 save(progress,report);
 console.log('frozen',report.candidateHash,'selection',report.selection.ranking,'seconds',elapsed());
 const fixtures=scenarios(true,20);
 const [validation]=await compare([chosen.weights],[],fixtures);
 if(incumbent.length){
  const [previous]=await compare([chosen.weights],incumbent,fixtures);
  delete previous.weights;
  report.vsLive=previous;
 }
 const [ablation]=await compare([chosen.weights],neutral,fixtures);
 delete validation.weights;delete ablation.weights;
 report.fixtures=fixtures;report.validation=validation;report.ablation=ablation;
 report.passed=(!report.vsLive||report.vsLive.margin>0)&&validation.margin>0&&validation.wins>=10&&validation.vp>=0&&ablation.margin>0&&
  validation.candidate.launched>=1&&validation.candidate.land>0&&validation.candidate.service>0;
 report.seconds=elapsed();
 checkFrozen();
 save(file('report'),report);
 console.log('holdout',compact(validation),'vs neutral',compact(ablation),'passed',report.passed,'seconds',report.seconds)
}
async function verify(){
 const r=read(file('report')), c=read(live).economy;
 if(!c||sha(encode(c))!==r.candidateHash||r.air!==air()||r.land!==land())throw Error('deployed weights mismatch');
 const [v]=await compare([c.weights],[],r.fixtures);
 const eq=JSON.stringify(v.records)===JSON.stringify(r.validation.records);
 save(file('verification'),{model:c.label,hash:r.candidateHash,land:land(),air:air(),reproduced:eq,...compact(v),episodes:v.episodes,minCash:v.minCash,maxLedgerError:v.maxLedgerError});
 console.log('reproduced',eq,compact(v));
 if(!eq)throw Error('results changed')
}
// Re-score the same frozen model if shared game mechanics change during
// iteration. Never use this operation for selection or to write weights.
async function retest(){
 const report=read(file('report')), c=read(live).economy;
 if(!c||sha(encode(c))!==report.candidateHash||report.air!==air()||report.land!==land())throw Error('frozen model changed');
 const [v]=await compare([c.weights],[],report.fixtures);
 const [z]=await compare([c.weights],neutral,report.fixtures);
 delete v.weights;delete z.weights;
 report.previousChecks=(report.previousChecks||[]).concat([{rules:compact(report.validation),neutral:compact(report.ablation)}]);
 report.retested=new Date().toISOString();
 report.validation=v;report.ablation=z;
 report.passed=v.margin>0&&v.wins>=10&&v.vp>=0&&z.margin>0&&v.candidate.launched>=1&&v.candidate.land>0&&v.candidate.service>0;
 checkFrozen();
 save(file('report'),report);
 console.log('frozen retest',compact(v),'vs neutral',compact(z),'passed',report.passed)
}
async function audit(){
 const r=read(file('report')), c=read(live).economy, last=read(file('neutral-finals'));
 if(!c||sha(encode(c))!==r.candidateHash||last.candidateHash!==r.candidateHash||r.air!==air()||r.land!==land())throw Error('live weights mismatch');
 const specs=[74219,359627].flatMap(seed=>['valley','basin','west','lake'].map((name,j)=>({...game(name,seed+1159*j,2160,1,false,false,7800),trace:true})));
 const [check]=await compare([c.weights],neutral,specs);
 checkFrozen();
 const replays=check.records.slice(0,last.episodes);
 for(const [i,{checkpoints,...row}] of replays.entries()){
  if(JSON.stringify(row)!==JSON.stringify(last.records[i]))throw Error('audit diverged at '+i);
 }
 for(const row of check.records){
  if(row.winner<0||!row.checkpoints.length||row.checkpoints.at(-1).ticks!==row.tick)throw Error('not settled');
  const end=row.checkpoints.at(-1).sides;
  if(end.some((x,t)=>Math.abs(x.replacements+x.upkeep-row.stats[t].service)>.011||x.land!==row.stats[t].land||x.air!==row.stats[t].air))throw Error('budget mismatch');
 }
 const result={candidateHash:r.candidateHash,opponent:'neutral',replayed:replays.length,extra:check.episodes-replays.length,...rate(check.records)};
 save(file('audit'),result);
 console.log('audit',compact(result),'fresh',compact(rate(check.records.slice(replays.length))),'total wins',check.records.filter(x=>x.winner===x.side).length);
}
function releaseGate(r,c,series){
 if(r.parent!==stamp()||sha(encode(c))!==r.candidateHash||r.air!==air()||r.land!==land())throw Error('candidate or baseline changed');
 if(!r.passed||!r.ablation||r.ablation.margin<=0||!r.vsLive||r.vsLive.margin<=0||r.vsLive.vp<0)throw Error('paired short test not passed');
 if(c.schema!==schema||c.weights.length!==size||!c.weights.every(x=>Number.isFinite(x)&&Math.abs(x)<=8))throw Error('invalid candidate');
 for(const [key,final] of Object.entries(series)){
  if(final.candidateHash!==r.candidateHash||final.parent!==r.parent||final.opponent!==key||final.records.length!==8)throw Error('mismatched '+key+' results');
  for(const [i,row] of final.records.entries()){
   const j=Math.floor(i/2);
   const expected=(key==='live'?489253:74219)+1159*j;
   if(row.side!==i%2||row.map!==['valley','basin','west','lake'][j]||row.seed!==expected||
      row.winner<0||row.minCash<0||row.stats.some(s=>s.ledger>.01))throw Error('incomplete mirrored games against '+key);
  }
  const stats=rate(final.records);
  const count=final.records.filter(x=>x.side===x.winner).length;
  if(stats.vp<=0||stats.wins<2||count<(key==='live'?5:4))throw Error('full-game check failed against '+key);
 }
}
function install(r,c,series){
 // Keep a restorable evaluation with the old weights. The game only ever
 // reads the combined runtime file and sees it through a single rename.
 const backup=path.join(__dirname,'history',r.parent);
 fs.mkdirSync(backup,{recursive:true});
 fs.copyFileSync(live,path.join(backup,'air_policy.json'));
 const docs=['report','finals','neutral-finals','live-finals','verification','audit','run/candidate'];
 for(const name of docs){
  const src=path.join(__dirname,name+'.json');
  if(!fs.existsSync(src))continue;
  fs.copyFileSync(src,path.join(backup,path.basename(src)));
 }
 const nextData={report:r,finals:series.rules,'neutral-finals':series.neutral,'live-finals':series.live,'run/candidate':c};
 for(const [name,data] of Object.entries(nextData))save(path.join(__dirname,name+'.json.tmp'),data);
 const pending=live+'.tmp';
 save(pending,{...read(live),economy:c});
 checkFrozen();
 for(const name of Object.keys(nextData)){
  const target=path.join(__dirname,name+'.json');
  fs.renameSync(target+'.tmp',target);
 }
 fs.renameSync(pending,live);
 console.log('active bundle',stamp());
}
async function smoke(){
 // One two-sided rehearsal of the longer training fixture without changing
 // the live benchmark files, running selection or publishing a model.
 const initial=read(live).economy;
 const [sample]=await compare([initial.weights],neutral,[{...training(3).at(-1),trace:true}]);
 if(sample.episodes!==2||sample.records.some(x=>x.tick<3000||x.checkpoints.length<2||x.stats.some(s=>s.service<=0||s.calls===0)))throw Error('no rotation observed in smoke test');
 checkFrozen();
 delete sample.weights;
 save(file('sample'),{...snapshot,...sample});
 console.log('later-game fixture OK',sample.records.map(x=>[x.tick,x.stats.map(s=>s.service),x.minCash]),'live unchanged');
}
async function sides(){
 // With identical policies, swapping the two weights repeats exactly the same
 // game. Vary the RNG seeds instead. Never include these rows in selection.
 const c=read(live).economy;
 const specs=[611417,849073].flatMap(seed=>['valley','basin','west','lake'].map((name,j)=>game(name,seed+937*j,2160,1,false,false,7800)));
 const records=await Promise.all(specs.map(async(job,i)=>{
  const [row]=await worker([{...job,blue:c.weights,red:c.weights}],i);
  if(row.winner<0||row.stats[0].calls!==row.stats[1].calls)throw Error('incomplete selfplay');
  return {...row,map:job.map};
 }));
 checkFrozen();
 const summary={hash:stamp(),candidateHash:sha(encode(c)),episodes:records.length,blue:records.filter(x=>x.winner===0).length,
  meanVp:round(mean(records.map(x=>x.stats[0].vp-x.stats[1].vp)))};
 save(file('sides'),{...summary,records});
 console.log('identical networks',summary,records.map(x=>[x.map,x.stats[0].vp,x.stats[1].vp]));
}
async function main(){
 if(args.includes('--sides'))return sides();
 if(args.includes('--smoke'))return smoke();
 if(args.includes('--audit'))return audit();
 if(args.includes('--retest'))return retest();
 if(args.includes('--verify'))return verify();
 if(args.some(x=>['--finals','--finals-neutral','--finals-live'].includes(x))){
  const key=args.includes('--finals-neutral')?'neutral':args.includes('--finals-live')?'live':'rules';
  const r=read(file('report')), c=read(frozen);
  if(sha(encode(c))!==r.candidateHash||r.air!==air()||r.land!==land()||(upcoming&&r.parent!==stamp()))throw Error('frozen weights mismatch');
  if(!upcoming&&sha(encode(read(live).economy))!==r.candidateHash)throw Error('live report mismatch');
  const maps=['valley','basin','west','lake'];
  const vs=key==='neutral'?neutral:key==='live'?read(live).economy.weights:[];
  const seed0=key==='live'?489253:74219;
  const [test]=await compare([c.weights],vs,maps.map((name,j)=>game(name,seed0+1159*j,2160,1,false,false,7800)));
  checkFrozen();
  delete test.weights;
  save(file(key==='rules'?'finals':key+'-finals'),{candidateHash:r.candidateHash,opponent:key,parent:r.parent,...test});
  console.log('finals',key,compact(test),test.records.map(row=>[row.map,row.side,row.winner,row.stats[0].vp,row.stats[1].vp]));
  return;
 }
 if(args.includes('--publish')||args.includes('--check')){
  for(const p of [frozen,...['report','finals','neutral-finals','live-finals'].map(file)])if(!fs.existsSync(p))throw Error('missing candidate evidence '+p+' (active policy unchanged)');
  const r=read(file('report')), c=read(frozen);
  const series={rules:read(file('finals')),neutral:read(file('neutral-finals')),live:read(file('live-finals'))};
  releaseGate(r,c,series);
  if(args.includes('--publish'))install(r,c,series);
  else console.log('eligible for review, active policy unchanged',r.candidateHash);
  return;
 }
 if(!upcoming)throw Error('training belongs under next/');
 return train()
}
if(require.main===module)main().catch(e=>{console.error(e);process.exitCode=1});
else module.exports={releaseGate,rate,cfg};
