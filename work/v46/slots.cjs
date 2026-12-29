module.exports=async p=>console.log(await p.evaluate(()=>{
 const check=(x,msg)=>{if(!x)throw Error(msg)};
 const a=sim.sides[0],g=focus(),h=sim.sides[1].groups[0];
 const u=unit(g,1,bases[0]),soft=unit(h,0,bases[0]),hard=unit(h,2,bases[0]);
 soft.spotted=hard.spotted=true;
 for(let x=100;x<700;x+=30){
  u.x=x;soft.x=x+30;hard.x=x+40;indexUnits();
  if(!inRiver(u.x,u.y)&&validFire(u,soft)&&validFire(u,hard))break
 }
 const ready=unit=>unit.weapons.forEach(w=>w.cd=0);
 const step=(v=u)=>{indexUnits();sim.t+=.2;sim.ticks++;fight(0,[v],h.units)};
 ready(u);step();
 check(sim.shots.length===3&&u.ammo===95.5,'concurrent '+JSON.stringify(sim.shots.map(q=>q.kind)));
 check(u.weapons.map(w=>w.target.k).join()==='0,2,0','split');
 for(let i=0;i<8;i++)step();
 check(sim.shots.length===4&&sim.shots.at(-1).kind==='mg','mg');
 step();check(sim.shots.at(-1).kind==='auto'&&sim.shots.length===5,'auto');
 check(Math.abs(u.weapons[1].cd-5.4)<.001,'missile timer');
 const v=unit(g,7,u);hard.x=u.x+10;ready(v);step(v);
 check(sim.shots.length===6&&sim.shots.at(-1).kind==='rifle','min range');
 soft.spotted=false;ready(v);step(v);check(sim.shots.length===6,'fog');
 const r=unit(g,0,u);ready(r);step(r);check(sim.shots.at(-1).kind==='rocket','rocket');
 soft.spotted=true;ready(u);u.ammo=.5;step();check(u.ammo===0&&sim.shots.at(-1).kind==='mg','ammo');
 const how=unit(g,4,u);how.g.active=false;ready(how);step(how);check(how.ammo===99.5&&!sim.shots.at(-1).gun,'defence');
 for(const t of catalog)check(t.weapons.every(w=>w.cycle>0&&w.cost>0&&tracePatterns[w.kind]&&(w.indirect||w.vs.length===6)),t.name);
 hud();check($('slotReadout').title.includes('9M113'),'hud');
 return [catalog.map(t=>t.weapons.length),sim.shots.map(q=>q.kind),$('slotReadout').title]
}))
