module.exports=async(p,snap)=>{
 const line=async()=>{await p.mouse.move(360,260);await p.mouse.down();await p.mouse.move(450,390,{steps:6});await p.mouse.move(635,280,{steps:8});await p.mouse.up()}
 await p.keyboard.press('d');await p.click('[data-width="2"]');await snap('width');
 await line();await p.click('#rosterBtn');await snap('flank');
 await p.keyboard.press('a');await line();
 console.log(await p.evaluate(()=>[focus().task,focus().plan?.flank,focus().units.every(u=>!u.column)]))
 await p.keyboard.press('z');
 console.log(await p.evaluate(()=>[focus().task,focus().plan?.width,focus().units.every(u=>u.column)]))
 await p.click('#workshopBtn');await p.locator('#library button').nth(6).click();await p.hover('[data-item="11"]');await snap('workshop');
}
