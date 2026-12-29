module.exports=async(p,snap)=>{console.log(await p.evaluate(()=>{
setPilot(true);
for(let s of [0,1]){sim.sides[s].roll=rng(4123+s*100);sim.sides[s].wingBias=s?1:-1}
const log=[];
for(let t of [6,45,90,150,210,270]){
 while(sim.t<t)tick();
 for(const a of sim.sides)for(const g of a.groups){
 if(g.aiOrder?.kind==='wing'&&g.line.some((q,i)=>i&&!dry(q).nb.includes(dry(g.line[i-1]))))throw Error('invalid corridor');
 if(g.aiOrder?.kind==='fill'&&g.units.some(u=>u.k===4&&u.slot&&D(u.slot,g.line[0])>245))throw Error('gun offset')
 }
 log.push([t,...sim.sides.map(a=>a.groups.filter(g=>g.id===3||g.id>=7).map(g=>[g.template??'R',g.aiOrder?.kind||g.task,Math.round(g.x),Math.round(g.y),g.plan?.head,g.plan?.tail,g.plan?.jam,g.aiOrder?.n.id,g.units.filter(combat).length,g.plan?.advance?.map(p=>[Math.round(p.x),Math.round(p.y)])].filter(v=>v!=null).join('/')).join(' '))])
}
hud();draw();return JSON.stringify(log)
}));}

