'use strict';
// Pure gate tests. No model installation, no writes to experiment logs.
const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const {releaseGate,rate,cfg}=require('./train.cjs');
const read=key=>fs.readFileSync(path.resolve(__dirname,key));
const sha=x=>crypto.createHash('sha256').update(x).digest('hex');
const runtime=read('../../godot/assets/air_policy.json'),active=JSON.parse(runtime);
const parent=sha(runtime),{economy,...air}=active;
const c=cfg(economy.weights);
const candidateHash=sha(JSON.stringify(c,null,2)+'\n');
const r={candidateHash,parent,air:sha(JSON.stringify(air,null,2)+'\n'),land:sha(read('../../godot/assets/validated_ai.json')),
 passed:true,ablation:{margin:1},vsLive:{margin:1,vp:1}};
// Only generate in-memory unit-test rows, unrelated to recorded performance.
function fixture(opponent){
 const records=Array.from({length:8},(_,i)=>{
  const j=Math.floor(i/2),side=i%2;
  const stats=[0,1].map(t=>({vp:side===t?1001:997,quality:side===t?3:1,eras:[0,0,0],ledger:0}));
  return {side,winner:side,minCash:42,map:['valley','basin','west','lake'][j],
   seed:(opponent==='live'?489253:74219)+1159*j,stats};
 });
 return {candidateHash,parent,opponent,records};
}
const series={rules:fixture('rules'),neutral:fixture('neutral'),live:fixture('live')};
assert.equal(rate(series.live.records).vp,4);
assert.doesNotThrow(()=>releaseGate(r,c,series));
const edits=[
 (x)=>x.report.parent='changed',
 (x)=>x.report.land='changed',
 (x)=>x.report.vsLive.margin=-1,
 (x)=>x.report.ablation.margin=-1,
 (x)=>x.candidate.weights[100]+=1,
 (x)=>x.matches.rules.records[1].side=0,
 (x)=>x.matches.neutral.records[2].stats[0].ledger=1,
 (x)=>x.matches.neutral.records[3].minCash=-1,
 (x)=>x.matches.rules.records[4].winner=-1,
 (x)=>x.matches.neutral.records.pop(),
 (x)=>x.matches.live.records[5].seed+=1,
 (x)=>x.matches.live.records[0].stats[1].vp=2000,
 (x)=>x.matches.live.records.slice(0,4).forEach(v=>v.winner=1-v.side),
 (x)=>x.matches.live.candidateHash='changed',
 (x)=>x.matches.rules.opponent='neutral'
];
for(const edit of edits){
 const data=JSON.parse(JSON.stringify({report:r,candidate:c,matches:series}));
 edit(data);
 assert.throws(()=>releaseGate(data.report,data.candidate,data.matches));
}
assert.equal(sha(read('../../godot/assets/air_policy.json')),parent);
console.log('Gate passed one eligible fixture and rejected',edits.length,'invalid variants, weights unchanged');
