module.exports=async(p,snap)=>{
 console.log(await p.evaluate(()=>{
 const ok=(b,m)=>{if(!b)throw Error(m)};
 function empty(){ok(sim.sides.every(s=>s.money===2160&&s.groups.every(g=>!g.units.length&&!g.queue.length&&!sumCounts(g.goal)&&!sumCounts(g.roster))),'start')}
 empty();$('cards').querySelector('.card').click();ok(focus().queue.length===1&&sim.sides[0].money===2140&&!focus().units.length,'manual');
 for(let i=0;i<40;i++)tick();ok(focus().units.length===1,'deploy');
 reset();hud();empty();$('workshopBtn').click();$('raiseKit').click();ok(allied().length===1&&focus().queue.length===20&&sim.sides[0].money===1690,'workshop');
 reset();hud();empty();setPilot(true);sim.sides.forEach((s,i)=>s.roll=rng(4123+i*100));tick();
 for(const s of sim.sides){
  const paid=s.groups.flatMap(g=>g.queue.map(q=>q.m));
  ok(!s.groups.some(g=>g.units.length)&&paid.length>=20&&Math.abs(costOf(paid)+s.money-2160-income()/300)<.01,'budget')
 }
 while(sim.t<145)tick();hud();draw();
 const log=sim.sides.map(s=>s.groups.map(g=>[g.units.length,g.task,Math.round(D(g,bases[g.s]))]));
 ok(log.every(a=>a.some(([n,t,d])=>n&&t!=='idle'&&d>180)),'AI deployment '+JSON.stringify(log));
 for(const old of [true,false]){prepare(old?8:16,74219,0,old);reset();hud();draw();empty();for(let i=0;i<35;i++)tick();ok(!focus().units.length&&!focus().queue.length,'manual auto purchase')}
 return JSON.stringify(log)
 }))
}
