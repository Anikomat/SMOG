module.exports=async(p,snap)=>{
 console.log(await p.evaluate(()=>{
 const results=[];
 function check(ok,msg){if(!ok)throw Error(msg);results.push(msg)}
 check(!hit.some(h=>h.g.s),'opening hidden');
 const g=allied()[0],h=sim.sides[1].groups[0];
 for(const a of sim.sides)for(const f of a.groups){f.units=[];f.contact=false}
 const tank=unit(g,2,P(310,420)),gun=unit(allied()[4],4,P(170,420)),enemy=unit(h,1,P(408,420)),hidden=unit(h,0,P(690,410));
 coverGround.fill(0);coverMap.fill(0);resetShroud();indexUnits();spotTargets();
 check(enemy.spotted&&tank.spotted&&!hidden.spotted&&h.last.x===408&&h.detected===1,'partial detection');
 function wall(from,to,kind,z=0){
  for(let y=395;y<=445;y++)for(let x=from;x<=to;x++){let i=coverIndex(x,y);coverMap[i]=kind;coverGround[i]=z}
 }
 wall(345,350,0,11);spotTargets();check(!enemy.spotted&&!tank.spotted,'ridge');
 wall(345,350,38);spotTargets();check(!enemy.spotted&&!sightLine(tank,enemy),'house');
 wall(342,362,6);spotTargets();check(!enemy.spotted&&!sightLine(tank,enemy),'forest');
 wall(342,362,0);wall(343,355,6);check(!sightLine(tank,enemy)&&sightLine(tank,enemy,true),'scout foliage advantage');wall(342,362,0);wall(345,350,38);
 gun.cd=tank.cd=0;fight(0,[tank,gun],[enemy,hidden]);check(!sim.shots.length,'no blind fire');
 const scout=unit(allied()[2],3,P(410,242));indexUnits();spotTargets();refreshShroud();
 check(enemy.spotted&&!hidden.spotted&&inSight(enemy)&&!inSight(hidden),'scout team vision');
 check(!validFire(tank,enemy),'no direct penetration');
 fight(0,[tank,gun],[enemy,hidden]);check(sim.shots.length===1&&sim.shots[0].gun&&!tank.target&&!h.contact,'scout directs artillery');
 scout.y=80;enemy.x=415;sim.t=15;spotTargets();refreshShroud();draw();
 check(!enemy.spotted&&!h.visible&&h.last.x===408&&known[mistIndex(h.last)]&&!inSight(h.last),'last known frozen');
 sim.t=90;draw();check(!hit.some(f=>f.g===h),'ghost expires');
 gun.cd=0;fight(0,[tank,gun],[enemy,hidden]);check(sim.shots.length===1,'lost spotter ceases fire');
 coverSource=null;reset();opening();changeView();draw();
 check(!known[mistIndex(bases[1])]&&lit[mistIndex(allied()[0].units[0])],'reset and overhead');return results
 }))
 await snap('fogTop')
 await p.evaluate(()=>{changeView();draw();setPilot(true);while(sim.t<65)tick();hud();draw()})
 await snap('fogPlay')
}
