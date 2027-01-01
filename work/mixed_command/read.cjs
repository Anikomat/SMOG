const fs=require('node:fs'),path=require('node:path')
function read(tag){
  const dir=path.join(__dirname,tag)
  return fs.readdirSync(dir).sort().filter(f=>f.endsWith('.jsonl')).flatMap(f=>fs.readFileSync(path.join(dir,f),'utf8').trim().split(/\r?\n/).map(JSON.parse))
}
const sum=(r,k)=>r.reduce((s,a)=>s+(typeof k==='function'?k(a):a[k]),0)
const average=(r,k)=>sum(r,k)/r.length
const median=(numbers)=>{
  const sorted=[...numbers].sort((a,b)=>a-b)
  return sorted.length?(sorted[(sorted.length-1)>>1]+sorted[sorted.length>>1])*.5:null
}
const dist=(nums)=>[Math.min(...nums),median(nums),Math.max(...nums)]
function stats(r){
 const ratio=(a,b)=>sum(r,a)/sum(r,b)
 const won=r.filter(x=>x.capture>=0)
 return {
   n:r.length, own:sum(r,'own'), joint:sum(r,'joint'), cap:median(won.map(x=>x.capture)), capped:average(r,x=>x.capture<0?x.t:x.capture),
   foot:ratio('alive','allies'), com:average(r,'left'), veh:average(r,'veh'),
   visited:ratio('visited','inf'), drop:median(r.flatMap(x=>x.drops)), lag:median(r.map(x=>x.lag)), far:ratio('far','time_on_foot'),
   solo:average(won,'solo'), early:sum(r,x=>Number(x.drops.some(d=>d>400))), arrived:ratio('arrived','inf'), fires:ratio('fires','inf'),
   fireAt:sum(r,'at_teams'), rifles:sum(r,'rifles'), rifleHits:sum(r,'rifle_hits'), rifleTrials:sum(r,x=>+(x.rifles>0)), hits:ratio('hits','inf'),
   silent:sum(r,'silent_loss'), veto:sum(r,x=>+(x.veto>0)), rescue:sum(r,'rescues'), noArrival:sum(r,x=>+(x.foot==-1)), zoneSec:average(r,'together'),
   hpLoss:sum(r,x=>x.allies-x.alive), active:sum(r,x=>+(x.fires>0)), carriers:sum(r,'rode'),shots:sum(r,'shots'),
   outside:average(r,'outside'), idle:average(r,'still')
 }
}
function group(r,k){return Object.entries(Object.groupBy(r,x=>k.map(i=>x[i]).join('-')))}
module.exports={read,stats,sum,average,median,group,dist}
if(require.main===module){
  const [tag='study',keys='layout,mode',columns='n own joint cap capped foot veh visited drop far zoneSec rifles rifleHits early veto rescue silent',...filters]=process.argv.slice(2)
  if(!/^[a-z0-9_-]+$/.test(tag))throw new Error("tag")
  const r=read(tag).filter(x=>filters.every(pair=>{
    const [k,v]=pair.split('=')
    return v!==undefined && String(x[k])===v
  }))
  const cols=columns.split(' ')
  console.log('comparison',cols.join(' '))
  for(const [key,rows] of group(r,keys.split(','))){
    const s=stats(rows)
    console.log(key,cols.map(c=>s[c]==null||!Number.isFinite(s[c])?'-':+s[c].toFixed(3)).join(' '))
  }
}
