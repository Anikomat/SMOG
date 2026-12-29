module.exports=async(p,snap)=>{
console.log(await p.evaluate(()=>{
 const b=objectives[7],u=allied()[0].units[0],f={...u,x:b.x,y:b.y};
 for(let i=1;i<=25;i++){sim.ticks=i;updateFlags([[],[]])}
 if(sim.sides.some(a=>a.score))throw Error('passive points');
 for(let i=26;i<=125;i++){sim.ticks=i;updateFlags([[f],[]])}
 if(b.owner!==0||!sim.sides[0].score||threatenedHub(1)!==b)throw Error('raid score');
 if(!sendSector(sim.sides[1].groups[3])||sim.sides[1].groups[3].lane!==b.id)throw Error('response');
 reset();setPilot(true);sim.sides.forEach((s,i)=>{s.roll=rng(4123+i*100);s.wingBias=i?1:-1});
 const log=[];
 for(const t of [6,90,160,230,300]){
  while(sim.t<t)tick();
  log.push([t,objectives.map(b=>b.owner).join(','),...sim.sides.map(a=>a.groups.filter(g=>g.id===3||g.aiOrder?.hub!=null||g.autoFront&&g.lane>=5).map(g=>[g.id,g.aiOrder?.hub??g.lane,g.task,Math.round(g.x),Math.round(g.y)]))])
 }
 hud();draw();return JSON.stringify(log)
}));await snap('end')
}
