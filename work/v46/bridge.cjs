module.exports=async(p,snap)=>{
 const result=await p.evaluate(()=>{
 prepare(16,74219,0,false);reset();const b=objectives[1],a=sim.sides[0];
 for(let side of sim.sides)for(let f of side.groups)f.units=[];
 let gs=a.groups.slice(0,2);sel=[0,1];
 const pts=[P(b.x-70,b.y),P(b.x+70,b.y),P(b.x+105,b.y-80)];
 for(const g of gs){
 clearPlan(g);g.auto=false;g.forming=false;g.task='idle';g.queue=[];
 formations[g.id+1].kinds.forEach((m,i)=>unit(g,m,dry(P(b.x-108-floor(i/3)*16,b.y+(i%3-1)*16+g.id*60))));
 g.x=b.x-131;g.y=b.y+g.id*60
 }
 indexUnits();give('flank',pts);
 const count=gs.map(g=>g.line.length);if(!count.every(x=>x===3))throw Error('split')
 for(let i=0;i<1300;i++){
 sim.ticks++;sim.t=sim.ticks/5;
 for(let g of gs){for(let u of g.units)u.prev=P(u.x,u.y);manage(g)}
 separateStops(a);if(gs.every(g=>g.units.every(u=>u.column.done)))break;
 }
 const data=gs.map(g=>[g.units.filter(u=>u.column.done).length,g.plan.steps.length,g.units.filter(u=>!u.column.done).slice(0,3).map(u=>[u.k,u.column.step,u.blocked,u.x-b.x,u.y-b.y])]);
 give('advance',[P(b.x+120,b.y-110),P(b.x+120,b.y+120)]);
 if(gs.some(g=>g.plan.flank||g.units.some(u=>u.column||u.role!=='advance')))throw Error('old order')
 for(let i=0;i<400;i++){
 sim.ticks++;sim.t=sim.ticks/5;
 for(let g of gs){for(let u of g.units)u.prev=P(u.x,u.y);manage(g)}
 separateStops(a)
 }
 hud();centerCamera(b,closeZoom(2));draw();
 return [data,gs.map(g=>[planSummary(g),g.line[0].y,g.line.at(-1).y])]
 })
 console.log(JSON.stringify(result));await snap('front')
}

