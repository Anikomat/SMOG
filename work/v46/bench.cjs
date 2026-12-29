module.exports=async(p,snap)=>{
 const q=f=>p.evaluate(f);
 await q(()=>{setPilot(true);while(sim.t<125)tick();hud();draw()});
 for(let level of [0,2,5.5]){
  await p.evaluate(level=>{
   if(level===0)opening();else centerCamera(objectives[1],closeZoom(level));
   draw()
  },level);
  await snap('battle'+level);
  console.log(await q(()=>{
   const results=[];
   for(let k=0;k<5;k++){
    let start=performance.now();
    for(let i=0;i<24;i++){acc=i%10*.019;draw()}
    results.push(+((performance.now()-start)/24).toFixed(2))
   }
   return {sx,hits:hit.length,results,median:results.sort((a,b)=>a-b)[2]}
  }))
 }
}
