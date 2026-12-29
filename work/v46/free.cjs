module.exports=async p=>console.log(await p.evaluate(()=>{
 const g=focus(),s=sim.sides[0];
 for(const a of sim.sides)for(const f of a.groups)f.units=[];
 g.auto=false;g.queue=[];const start=dry(P(215,450)),goal=dry(P(480,568));
 const u=unit(g,1,start);indexUnits();
 const path=route(u,goal),ids=path.map(n=>n.id).join();
 u.path=path.slice();u.dest=goal;
 let length=0,hits=0;
 for(let i=0;i<600&&u.path.length;i++){
  const prev=P(u.x,u.y);march(u);length+=D(prev,u);
  if(i>8&&D(u,u.cell)<.3)hits++;
  if(near(u)!==u.cell||inRiver(u.x,u.y))throw Error('bad cell')
 }
 if(u.cell!==goal||D(u,goal)<1||hits>4||route(start,goal,1).map(n=>n.id).join()!==ids)throw Error('movement '+[D(u,goal),hits]);
 const old=P(u.x,u.y);
 for(let i=0;i<20;i++){u.prev=P(u.x,u.y);separateStops(s)}
 if(D(old,u)>.02)throw Error('drift');
 const sample=[path.length,hits,Math.round(length),D(u,goal)];
 for(let j=0;j<14;j++)unit(g,j%3,dry(P(200,340+j*16)));
 indexUnits();lineOrder(g,'advance',[P(470,315),P(522,575)]);
 for(let i=0;i<600;i++){
  sim.ticks++;sim.t=sim.ticks/5;
  for(let v of g.units)v.prev=P(v.x,v.y);
  manage(g);separateStops(s);
 }
 const arrived=g.units.filter(v=>v.cell===v.slot).length;
 const off=g.units.filter(v=>D(v,v.cell)>1).length;
 if(arrived!==15||off!==15)throw Error('line '+[arrived,off]);
 return {sample,arrived,off}
}));

