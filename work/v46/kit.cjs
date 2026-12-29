module.exports=async(p,snap)=>{
 await p.setViewportSize({width:1280,height:720});await p.click('#workshopBtn');await p.locator('#library button').nth(7).click();await snap('kit')
 await p.fill('#kitName','试编炮群');await p.click('#saveKit');await p.click('#raiseKit');await snap('queue')
 await p.selectOption('#cards select[data-class="2"]','11');await p.click('[data-model="11"]');
 console.log(await p.evaluate(()=>{
 const g=focus(),funds=sim.sides[0].money;
 if(g.queue.length!==21||g.roster[11]!==1||funds!==2160-costOf(formations[7].kinds)-94)throw Error('purchase')
 for(let i=0;i<450;i++)tick();
 const types=g.units.map(u=>u.type.name);if(!g.units.some(u=>u.m===11))throw Error('failed deployment '+JSON.stringify(types));
 const i=g.units.findIndex(u=>u.m===11);registerCell(g.units[i],null);g.units.splice(i,1);
 for(let i=0;i<70;i++)tick();
 if(!g.units.some(u=>u.m===11))throw Error('replacement')
 hud();draw();return [funds,types,orgMax(g),sim.sides[1].groups.map(f=>f.name)]
 }));await snap('test')
 await p.reload();await p.click('#workshopBtn');console.log(await p.locator('#library button').allTextContents());
}
