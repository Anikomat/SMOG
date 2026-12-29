module.exports=async(p,snap)=>{
 await p.evaluate(()=>{setPilot(true);while(sim.t<125)tick();hud();centerCamera(objectives[1],closeZoom(2));draw()})
 await snap('crossing')
 console.log(await p.evaluate(async()=>{
 let results=[];sim.speed=5;sim.paused=false;
 for(let mode of ['overview','pan','zoom','battle']){
 if(mode==='overview')opening();else centerCamera(objectives[1],closeZoom(mode==='battle'?5.5:2));
 let a=[],last=performance.now(),start=last;
 for(let i=0;performance.now()-start<1600;i++){
 if(mode==='pan')pan.x+=Math.sin(i*.05)*6;
 if(mode==='zoom'&&i%8===0)zoomBy(i%128<64?1.12:1/1.12);
 await new Promise(requestAnimationFrame);
 let now=performance.now();a.push(now-last);last=now
 }
 a.sort((a,b)=>a-b);results.push([mode,a.length,a[Math.floor(a.length*.95)],a.at(-1)])
 }
 sim.paused=true;return [results,unitCache.size,footCache.size,bursts.filter(Boolean).length,sim.t]
 }))
 await snap('close')
}
