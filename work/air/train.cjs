'use strict';
// One bounded experiment. No scheduled tasks, no editing of the land bundle.
// node work/air/train.cjs       (run from the repository root)
const fs=require('fs'), path=require('path'), crypto=require('crypto');
const {spawn}=require('child_process');
const tempo=process.argv.includes('--tempo');
const root=path.resolve(__dirname,'../..'), res=path.join(root,'godot');
const dir=tempo?path.join(root,'work/tempo/air'):path.join(__dirname,'run');
const shift=tempo?5210000:0;
const exe=path.join(root,'work/engine/Godot_v4.5.1-stable_win64_console.exe');
const output=path.join(res,'assets/air_policy.json');
const sha=p=>crypto.createHash('sha256').update(fs.readFileSync(p)).digest('hex');
// Check the immutable air section independently of the co-packaged economy.
function airDigest(path){
 const {economy,...air}=JSON.parse(fs.readFileSync(path));
 return crypto.createHash('sha256').update(JSON.stringify(air,null,2)+'\n').digest('hex')
}
const army=path.join(res,'assets/validated_ai.json'), land=sha(army);
fs.mkdirSync(dir,{recursive:true});
const experimentSeed=852107+shift;
let state=experimentSeed;
const random=()=>{state=(Math.imul(1664525,state)+1013904223)>>>0;return (state+.5)/4294967296};
const normal=()=>Math.sqrt(-2*Math.log(random()))*Math.cos(6.2831853*random());
const schema='air-sector-3',size=185,workers=6,generations=4,pop=8,ticks=tempo?520:445;
const mean=xs=>xs.reduce((s,x)=>s+x,0)/Math.max(1,xs.length);
const round=n=>Number(n.toFixed(4));
const save=(p,data)=>fs.writeFileSync(p,JSON.stringify(data,null,2)+'\n');
const fw=()=>Array.from({length:size},(_,j)=>j===size-1?0:j>=176?normal()*.14:normal()*.33);
const vary=(w,s)=>w.map((x,i)=>Math.max(-2,Math.min(2,x+normal()*s*(i>=176?1.28:1))));
function worker(jobs,i) {
 const tmp=path.join(dir,'worker'+i);
 const source=tmp+'.in.json', out=tmp+'.out.json',log=tmp+'.log';
 save(source,jobs);
 // Invalidate old output on an interrupted run.
 save(out,[]);
 return new Promise((resolve,reject)=>{
  const child=spawn(exe,['--headless','--path',res,'--log-file',log,'--script','tests/air_arena.gd','--',source,out],
   {cwd:root,windowsHide:true,env:{...process.env,APPDATA:path.join(root,'work/migration/profile')}});
  let msg='';
  for(const stream of [child.stdout,child.stderr])stream.on('data',b=>msg+=b);
  child.on('error',reject);
  child.on('close',code=>{
   try {
    if(code||/SCRIPT ERROR|ERROR:|FAIL/.test(msg))throw Error(msg.slice(0,1500));
    const rows=JSON.parse(fs.readFileSync(out));
    if(rows.length!==jobs.length||!rows.every(r=>r.tick===ticks&&r.calls.every(n=>n>0)&&r.quality.every(Number.isFinite)))throw Error('invalid episode '+i);
    save(source,[]);
    resolve(rows);
   }catch(e){reject(e)}
  })
 })
}
async function compare(candidates,opponent,arenas){
 const jobs=[];
 for(let k=0;k<candidates.length;k++)for(const [map,seed,small=false] of arenas)for(let t=0;t<2;t++){
  let w=candidates[k],blue=t?opponent:w,red=t?w:opponent;
  jobs.push({k,t,map,seed,small,blue,red,ticks})
 }
 const slots=Array.from({length:Math.min(workers,jobs.length)},(_,j)=>jobs.filter((_,i)=>i%Math.min(workers,jobs.length)===j));
 const results=await Promise.all(slots.map(worker));
 const rows=jobs.map((job,i)=>({...results[i%slots.length][Math.floor(i/slots.length)],k:job.k,t:job.t}));
 return candidates.map((weights,k)=>{
  const records=rows.filter(r=>r.k===k);
  const diff=records.map(r=>r.quality[r.t]-r.quality[1-r.t]);
  // Average the two sides of each episode before measuring consistency.
  let pairs=[];
  for(let i=0;i<diff.length;i+=2)pairs.push((diff[i]+diff[i+1])*.5);
  const margin=mean(pairs),wins=pairs.filter(n=>n>0).length;
  const fitness=margin+.15*Math.min(...pairs)+3*wins/pairs.length;
  return {weights,margin:round(margin),fitness:round(fitness),wins,pairs:pairs.map(round),records}
 })
}
function reduce(rows,idx){
 let out={};
 for(const f of ['launched','interceptions','strikes','assist','support','air_damage','gun','sam','returned','lost'])out[f]=round(mean(rows.map(r=>r.stats[idx(r)][f])));
 for(const f of ['quality','cover','losses'])out[f]=round(mean(rows.map(r=>r[f][idx(r)])));
 return out
}
async function run(){
 const start=Date.now(), baseline=fs.existsSync(output)?JSON.parse(fs.readFileSync(output)):null;
 if(baseline&&(baseline.schema!==schema||baseline.weights.length!==size))throw Error('incompatible incumbent');
 const base=baseline?.weights||[], history=[];
 let center=base.length?base:fw(),champion=base,hall=[];
 let games=0;
 const report={schema,seed:experimentSeed,stateAfterInit:state,land,workers,ticks,started:new Date().toISOString(),history};
 for(let g=0;g<generations;g++){
  const sigma=tempo ? .115-.017*g : .21-.033*g;
  let candidates=[];
  for(let j=0;j<pop/2;j++){
   const positive=vary(center,sigma);
   candidates.push(positive,positive.map((x,i)=>2*center[i]-x))
  }
  const arenas=[['valley',22393+37*g],['basin',18900+31*g],['valley',21335+19*g,true],['basin',14592+37*g,true],['valley',19821+39*g,!!(g%2)],['basin',57817+13*g,!(g%2)]];
  if(shift)for(const a of arenas)a[1]+=shift;
  const scores=(await compare(candidates,champion,arenas)).sort((a,b)=>b.fitness-a.fitness);
  champion=scores[0].weights;
  hall.push(champion);
  center=champion.map((x,i)=>.17*center[i]+.45*x+.25*scores[1].weights[i]+.13*scores[2].weights[i]);
  games+=pop*2*arenas.length;
  history.push({generation:g+1,arenas,fitness:scores.map(s=>s.fitness),margins:scores.map(s=>s.margin)});
  console.log('round',g+1,'episodes',games,'best',scores[0].margin,'s',Math.round((Date.now()-start)/1000));
  save(path.join(dir,'progress.json'),report)
 }
 // Selection uses only the two training maps, then freezes the sole candidate.
 const tune=[['valley',23815],['basin',1329],['valley',7285],['basin',23220],['valley',6334,true],['basin',6230,true],['valley',8987,true],['basin',4240,true],['valley',19557,true],['basin',18082,true],['basin',68192],['valley',71903]].map(([m,s,z])=>[m,s+14897+shift,z]);
 hall.push(center);
 const ranking=(await compare(hall,base,tune)).sort((a,b)=>b.fitness-a.fitness);
 games+=hall.length*tune.length*2;
 const best=ranking[0];
 report.selection={arenas:tune,margins:ranking.map(s=>s.margin),fitness:ranking.map(s=>s.fitness)};
 report.train=games;
 console.log('selection',report.selection.margins,'training games',games);
 const weights=best.weights.map(v=>Number(v.toFixed(7)));
 const holdout=[['west',41602],['lake',33041],['west',31534],['lake',27656],['west',48651],['lake',57427],['west',61912],['lake',65523],['west',73197],['lake',83644],['west',91301],['lake',100210],['basin',300401],['valley',366087],['basin',318720],['valley',652301],['basin',723461],['valley',421738],['basin',297322],['valley',811318],['basin',97190],['valley',90270],['basin',843191],['valley',456719]].map(([key,s])=>[key,s+26067+shift]);
 const result=(await compare([weights],base,holdout))[0];
 const {records,pairs,margin,wins}=result;
 const challenger=reduce(records,r=>r.t),incumbent=reduce(records,r=>1-r.t);
 report.validation={episodes:records.length,margin,wins,pairs,challenger,incumbent,records};
 // The objective is short-episode air task utility, never an RTS win rate.
 report.passed=margin>0&&wins>=Math.ceil(holdout.length/2)&&challenger.launched>=2&&challenger.assist>0&&challenger.interceptions>0&&challenger.lost<=incumbent.lost+.65;
 if(land!==sha(army))throw Error('land network changed during experiment');
 const cfg={schema,label:tempo?'Air 02':'Air 01',shape:[21,8,1],objective:'air-task-utility-v1',training:games,validation:records.length,weights};
 const dst=tempo?path.join(dir,'candidate.json'):report.passed&&!baseline?.economy?output:path.join(dir,'unpromoted.json');
 save(dst,cfg);
 report.hash=sha(dst);
 report.elapsed_s=round((Date.now()-start)*.001);
 if(tempo){ report.incumbent=airDigest(output);save(path.join(dir,'report.json'),report) }
 else save(path.join(__dirname,baseline?.economy?'candidate-report.json':'report.json'),report);
 console.log('validation',JSON.stringify({margin,wins,pairs,challenger,incumbent,passed:report.passed,seconds:report.elapsed_s}));
}
// Replay frozen validation sides against the original rule policy, without
// modifying either network or taking any optimization steps.
async function verify(){
 const prior=JSON.parse(fs.readFileSync(path.join(__dirname,'report.json')));
 const deployed=JSON.parse(fs.readFileSync(output));
 if(prior.hash!==airDigest(output)||land!==prior.land||deployed.schema!==schema)throw Error('checkpoint mismatch');
 const games=prior.validation.records.filter(r=>r.t===0).map(r=>[r.map,r.seed]);
 const [v]=await compare([deployed.weights],[],games);
 const current=v.records.map(row=>row.quality);
 const reproducible=JSON.stringify(current)===JSON.stringify(prior.validation.records.map(r=>r.quality));
 const data={model:deployed.label,hash:airDigest(output),land,episodes:current.length,margin:v.margin,pairedWins:v.wins,reproducible,
  flight:reduce(v.records,r=>r.t),rules:reduce(v.records,r=>1-r.t)};
 save(path.join(__dirname,'verification.json'),data);
 console.log('Frozen check',data);
 if(!reproducible)throw Error('changed scores');
}
(process.argv.includes('--verify')?verify():run()).catch(e=>{console.error(e);process.exitCode=1})
