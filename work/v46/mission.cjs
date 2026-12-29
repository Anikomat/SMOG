module.exports=async(p,snap)=>{
 const test=await p.evaluate(()=>{
 const g=focus();
 $('rosterBtn').click();$('gateSelect').value='0';$('gateSelect').dispatchEvent(new Event('change'));
 add(4,g);for(let i=0;i<30;i++)tick();
 const gun=g.units[0];
 if(!gun||gun.x>=hx||!nearEntry(gun)||g.entry!==0)throw Error('gate');
 const z=P(gun.x+230,gun.y+50);
 centerCamera(z,3);hud();draw();
 return [loc(z),loc(P(z.x+65,z.y)),gun.x,gun.y]
 });
 console.log(test);
 await p.click('#fireBtn');await snap('panel');
 await p.click('#paintZone');
 await p.mouse.move(test[0].x,test[0].y);await p.mouse.down();await p.mouse.move(test[1].x,test[1].y,{steps:14});await p.mouse.up();
 await snap('zone');
 console.log(await p.evaluate(()=>{
 const a=sim.sides[0],z=a.zone,g=focus(),u=g.units[0];
 if(!z||Math.abs(z.r-65)>6||g.task!=='idle')throw Error('drag');
 const ammo=u.ammo;
 for(let i=0;i<4;i++)tick();
 if(ammo-u.ammo!==3||!sim.shots.some(q=>q.gun&&q.s===0&&D(q.b,z)<z.r+80))throw Error('fire '+u.ammo);
 if(areaAim(u,P(1500,1500))||areaAim(u,{x:1500,y:1500,r:20}))throw Error('range');
 setBarrage(null);u.weapons[0].cd=0;tick();if(a.zone||u.ammo!==ammo-3)throw Error('clear');
 for(const s of sim.sides)for(const e of s.entries)if(!e.cells.length||e.cells.some(n=>Math.min(n.x,N-n.x)>=hx))throw Error('edge');
 return [z,u.ammo,sim.shots.length]
 }))
}
