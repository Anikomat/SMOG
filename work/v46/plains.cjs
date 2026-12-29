module.exports=async(p,snap)=>{
 console.log(await p.evaluate(()=>{
 const verify=()=>{
 if(objectives.length!==9||allied().length!==9||new Set(allied().filter(g=>g.autoFront).map(g=>g.lane)).size!==5)throw Error('lanes');
 for(let k=0;k<6;k++)if(canSwim(k))throw Error('water');
 const b=objectives[2],y=(b.y+objectives[1].y)/2;
 for(let k of [0,1,3]){
  const start=dry(P(b.x-N*.1,y)),end=dry(P(b.x+N*.1,y));
  const path=route(start,end,k);
  if(!path.length||path.some(n=>n.wet))throw Error('lake route')
 }
 return [N,roads.length,buildings.length,hex.filter(n=>n.wet).length]
 };
 let stats=[verify()];setPilot(true);sim.sides.forEach((s,i)=>s.roll=rng(1000+i));
 while(sim.t<95){
  tick();
  for(let a of sim.sides)for(let g of a.groups)for(let u of g.units)if(inRiver(u.x,u.y))throw Error('wet')
 }
 hud();draw();return JSON.stringify([stats,objectives.map(b=>[b.owner,b.contested]),sim.sides.map(s=>s.loss)])
 }));await snap('five');
 console.log(await p.evaluate(()=>{
 let results=[];
 for(let [size,style] of [[8,3],[24,3],[32,3],[16,0],[8,4]]){
  prepare(size,74219,style===4?0:style,style===4);reset();
  if(biome===3)for(const {groups} of sim.sides)for(const g of groups)if(g.autoFront){
   const b=objectives[g.lane];
   if(g.units.some(u=>(u.x-b.x)*(g.s?1:-1)<=57))throw Error('spawn inside or beyond objective '+size)
  }
  results.push([N,biome,objectives.length,allied().length,canSwim(0)])
 }
 return JSON.stringify(results)
 }))
}
