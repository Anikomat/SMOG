const fs=require('fs');
let s=fs.readFileSync('sim.js','utf8').replace(' guideKey=radarKey=\'\';'," guideKey=radarKey='';\n directGrid.build([]);for(let grid of supportGrid)grid.build([]);")
fs.writeFileSync('sim.js',s);
let test=fs.readFileSync('state.cjs','utf8').split(' console.log(await p.evaluate')[0]+ `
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
`
fs.writeFileSync('scales.cjs',test)
