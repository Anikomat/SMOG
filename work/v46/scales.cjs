module.exports=async(p,snap)=>{
 await p.evaluate(()=>{setPilot(true);for(let s=0;s<2;s++)for(let i=0;i<36;i++){
 let lane=i%3,b=objectives[lane];makeGroup(s,'增援'+i,formations[lane].kinds,b.x+(s?1:-1)*(55+90*Math.floor(i/12)),b.y+((Math.floor(i/3)%4)-1.5)*85,lane,'advance',lane)
}incomeMultiplier=5;indexUnits();for(let i=0;i<35;i++)tick();hud();centerCamera(objectives[1],closeZoom(2));draw()})


 for(let sx0 of [0,1.3,5.5]){
  await p.evaluate(z=>{if(z)centerCamera(objectives[1],closeZoom(z));else opening();draw()},sx0)
  await snap('scale'+sx0)
  console.log(await p.evaluate(async()=>{
   const times=[];let now=performance.now(),start=now;sim.speed=5;sim.paused=false;
   while(now-start<2400){
    await new Promise(requestAnimationFrame);let next=performance.now();times.push(next-now);now=next
   }
   sim.paused=true;times.sort((a,b)=>a-b);
   return [sx,sim.t,sim.sides.map(s=>s.groups.reduce((n,g)=>n+g.units.length,0)),times.length,...[.5,.95,.999].map(f=>times[Math.floor(f*times.length)])]
  }))
 }
}
