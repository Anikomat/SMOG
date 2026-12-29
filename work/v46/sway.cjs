module.exports=async(p,snap)=>{
 console.log(await p.evaluate(()=>{
 const update=advanceVisualOffset;
 function run(on){
  reset();sim.pilot=true;sim.sides.forEach((a,i)=>a.roll=rng(12345+i));
  advanceVisualOffset=on?update:()=>{};
  let hash=0,max=[0,0,0,0,0,0],shots=0;
  for(let i=0;i<325;i++){
   tick();
   for(const a of sim.sides)for(const g of a.groups)for(const u of g.units){
    for(const x of [u.x,u.y,u.hp,u.ammo,u.spotted?1:0,g.org])hash=Math.imul(hash^Math.round(x*10000),16777619);
    let d=D(u,displayPosition(u,1));
    max[u.k]=Math.max(max[u.k],d);
    if(!Number.isFinite(d)||d>4.7||!on&&d)throw Error('offset out of range');
   }
   for(let q of sim.shots)if(q.t===sim.t){
    if(q.gun&&q.impact!==q.b)throw Error('shifted artillery');shots++
   }
  }
  return {hash,max,shots}
 }
 let a=run(false),b=run(true);
 if(a.hash!==b.hash||a.shots!==b.shots||!b.shots||b.max[0]<1)throw Error(JSON.stringify([a,b]));
 const g=allied()[0],u=g.units.find(u=>u.sway);
 centerCamera(g,8);hud();draw();
 const pos=displayPosition(u);draw();if(D(pos,displayPosition(u))>0)throw Error('paused drift');
 const sample={...u,sway:{...u.sway},motion:0};for(let i=0;i<20;i++)advanceVisualOffset(sample);
 if(sample.sway.x||sample.sway.y)throw Error('not settled');
 return JSON.stringify([a,b])
 }));await snap('motion')
}
