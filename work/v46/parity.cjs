module.exports=async(p,snap)=>{
 const stats=await p.evaluate(async()=>{
  const checksum=values=>values.reduce((a,n)=>Math.imul(a^n,16777619)>>>0,2166136261)
  const digest=()=>checksum(sim.sides.flatMap(a=>a.groups.flatMap(g=>g.units.flatMap(u=>[Math.round(u.x*1000),Math.round(u.y*1000),Math.round(u.hp*1000),u.ammo,u.spotted?1:0]))))
  let result=[];
  setPilot(true);
  for(let n=0;n<4;n++){
   for(let i=0;i<75;i++)tick();
   result.push([sim.t,digest(),checksum(lit),checksum(known)])
  }
  if(typeof mistWorker!=='undefined'){
   if(!mistWorker)throw Error('missing worker');
   const expected=checksum(lit);lit.fill(0);sim.paused=false;refreshShroud();sim.paused=true;
   for(let i=0;mistPending&&i<100;i++)await new Promise(r=>setTimeout(r,15))
   if(mistPending||!mistWorker||checksum(lit)!==expected)throw Error('async mismatch');
   console.log('worker matches main thread')
  }
  return result
 })
 console.log(stats)
}
