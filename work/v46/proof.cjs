module.exports=async(p,snap)=>{
await p.click('#create')
await snap('group')
await p.click('.card[data-k="1"]')
await p.dragAndDrop('.card[data-k="3"]','.entry[data-g="0"]')
console.log(await p.evaluate(()=>[focus().goal,allied()[0].goal,$('balance').textContent]))
await p.click('#rosterBtn')
await p.click('#pilot');await p.click('#run');await p.waitForTimeout(700);await p.click('#run')
console.log(await p.evaluate(()=>[sim.t,sim.pilot,sim.paused]))
await p.evaluate(()=>{
let canvas=document.createElement('canvas');canvas.width=1200;canvas.height=590;canvas.id='proof';canvas.style='position:fixed;inset:0;width:1200px;height:590px;z-index:9999';document.body.append(canvas)
let saved=c;c=canvas.getContext('2d');c.imageSmoothingEnabled=false;c.fillStyle='#061520';c.fillRect(0,0,1200,590)
for(let k=0;k<6;k++){
 let x=100+k*200;c.font='24px Field12';c.fillStyle='#93deea';c.textAlign='center';c.fillText(art29[k][0],x,48)
 for(let i=0;i<3;i++){
 let y=180+i*167;c.fillStyle='#102533';c.fillRect(x-97,y-102,194,164)
 let yaw=[-Math.PI/4,.1,Math.PI*1.08][i],u={k,g:{s:i===2?1:0},yaw,aim:yaw,motion:0,travel:0,fired:-1}
 c.save();c.translate(x,y+(k===4?21:0));c.scale(k===0?10:8,k===0?10:8);if(k)spriteUnit(u,1);else spriteFoot(u,1,false);c.restore()
 }
}c=saved})
await p.locator('#proof').screenshot({path:__dirname+'/sprites.png'})
}
