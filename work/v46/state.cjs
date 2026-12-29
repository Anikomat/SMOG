module.exports=async(p,snap)=>{
 await p.evaluate(()=>{setPilot(true);for(let s=0;s<2;s++)for(let i=0;i<36;i++){
 let lane=i%3,b=objectives[lane];makeGroup(s,'增援'+i,formations[lane].kinds,b.x+(s?1:-1)*(55+90*Math.floor(i/12)),b.y+((Math.floor(i/3)%4)-1.5)*85,lane,'advance',lane)
}incomeMultiplier=5;indexUnits();for(let i=0;i<35;i++)tick();hud();centerCamera(objectives[1],closeZoom(2));draw()})

 console.log(await p.evaluate(async()=>{
 const out=[];
 for(let n of [60,125,220]){
 let start=performance.now();while(sim.ticks<n)tick();
 let elapsed=performance.now()-start;
 let str=JSON.stringify(sim.sides.map(a=>a.groups.map(g=>[g.org,g.units.map(u=>[u.x,u.y,u.hp,u.ammo,u.k,u.weapons.map(w=>w.cd)])])));
 let hash=0;for(let i=0;i<str.length;i++)hash=(Math.imul(31,hash)+str.charCodeAt(i))|0;
 out.push([n,hash,Math.round(elapsed)])
 }
 return out
 }))
}