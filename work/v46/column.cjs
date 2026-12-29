module.exports=async(p,snap)=>{
 console.log(await p.evaluate(()=>{
 const g=focus(),a=sim.sides[0];
 for(let side of sim.sides)for(let f of side.groups)f.units=[];
 clearPlan(g);g.auto=false;g.forming=false;g.task='idle';g.queue=[];
 const at=dry(P(270,490));
 const kinds=formations[7].kinds;
 kinds.forEach((m,i)=>unit(g,m,dry(P(at.x-15*floor(i/3),at.y+(i%3-1)*16))));
 indexUnits();g.x=at.x;g.y=at.y;
 const points=[at,P(at.x+120,at.y),P(at.x+120,at.y-125),P(at.x+28,at.y-125)];
 const old=g.units.map(u=>u.m);
 give('advance',[at,points[1]]);give('flank',points);
 if(g.plan.advance||!g.units.every(u=>u.role==='flank'))throw Error('mix');
 const passed=new Set();
 for(let i=0;i<1100;i++){
 sim.ticks++;sim.t=sim.ticks/5;
 for(let u of g.units)u.prev=P(u.x,u.y);
 manage(g);separateStops(a);
 for(let u of g.units)if(D(u,points[1])<30)passed.add(u)
 if(g.units.every(u=>u.column.done))break;
 }
 centerCamera(points[1],closeZoom(2));draw();hud();
 return {t:sim.t,passed:passed.size,n:g.plan.steps.length,done:g.units.filter(u=>u.column.done).length,stuck:g.units.filter(u=>!u.column.done).map(u=>[u.m,u.column.step,u.column.row,u.blocked,u.x,u.y])}
 }))
 await snap('line')
}
