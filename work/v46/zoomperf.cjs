module.exports=async(p,snap)=>{
 await p.evaluate(()=>{setPilot(true);while(sim.t<65)tick();hud();draw()});
 console.log(await p.evaluate(async()=>{
 let stats={},out=[];
 for(let name of ['tick','draw','hud','spotTargets','refreshShroud','drawLandscape','drawShroud','drawUnits','harden','effects','clipScenery','layerEnd','overview','groupMap']){
 let f=eval(name),wrapper=function(...args){let z=stats[name]||(stats[name]=[0,0,0]),t=performance.now(),v=f(...args),d=performance.now()-t;z[0]++;z[1]+=d;z[2]=Math.max(z[2],d);return v};eval(name+'=wrapper')
 }
 for(let mode of ['wide','mid','near','pan','wheel']){
 sim.paused=true;if(mode==='wide')opening();else centerCamera(objectives[1],closeZoom(mode==='mid'?2:5.5));draw()
 await new Promise(r=>setTimeout(r,550))
 let frames=[],last=performance.now(),s=last;stats={};sim.speed=2;sim.paused=false;
 for(let i=0;last-s<1900;i++){
 if(mode==='pan')pan.x+=Math.sin(i*.08)*12;
 if(mode==='wheel'&&i%4===0)zoomBy(i%48<24?1.16:1/1.16);
 await new Promise(requestAnimationFrame);let now=performance.now();frames.push(now-last);last=now
 }
 frames.sort((a,b)=>a-b);out.push([mode,frames.length,...[.5,.95,1].map(n=>Math.round(frames[Math.ceil(frames.length*n)-1])),Object.entries(stats).map(([k,v])=>k+' '+v.map(Math.round).join('/')).join(' ')])
 }
 sim.paused=true;return out
 }))
 await snap('zoomEnd')
}
