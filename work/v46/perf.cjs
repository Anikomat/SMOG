module.exports=async(p,snap)=>{
 await p.evaluate(()=>{setPilot(true);while(sim.t<125)tick();hud();centerCamera(objectives[1],closeZoom(2));draw()})
 await snap('game')
 const client=await p.context().newCDPSession(p);await client.send("Profiler.enable");await client.send("Profiler.start");
 console.log(await p.evaluate(async()=>{
 let frames=[],stats={},last=performance.now(),start=last
 for(let name of ['tick','draw','hud','refreshControl','commandAI','drawUnits','fight','manage','separateStops','harden','effects','clipScenery']){
 let f=eval(name),z=stats[name]=[0,0,0],wrapper=function(...args){let t=performance.now(),v=f(...args),d=performance.now()-t;z[0]++;z[1]+=d;z[2]=Math.max(z[2],d);return v};eval(name+'=wrapper')
 }
 sim.speed=5;sim.paused=false;
 while(performance.now()-start<4900){await new Promise(requestAnimationFrame);let now=performance.now();frames.push(now-last);last=now}
 sim.paused=true;frames.sort((a,b)=>a-b);
 return [sim.t,frames.length,frames.filter(n=>n>33).length,...[.5,.95,1].map(n=>frames[Math.ceil(frames.length*n)-1]),Object.entries(stats).map(([k,v])=>k+' '+v.map(Math.round).join('/')).join(' ')]
 }))
 let {profile}=await client.send("Profiler.stop");let m={};for(let n of profile.nodes){let k=n.callFrame.functionName;m[k]=(m[k]||0)+n.hitCount}
 console.log(Object.entries(m).sort((a,b)=>b[1]-a[1]).slice(0,24))
}
