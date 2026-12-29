module.exports=async(p,snap)=>{
 for(let [width,height] of [[1280,720],[1024,768],[1440,900]]){
 await p.setViewportSize({width,height});await snap("ui"+width)
 console.log(width,await p.evaluate(()=>[document.body.scrollWidth,document.querySelector('header').scrollWidth,$('dock').scrollWidth,$('dock').clientWidth,$('pairPanel').offsetHeight]))
 }
 await p.click('#fireBtn');await snap('fire');await p.click('#rosterBtn');
 await p.click('#newMap');await snap('generate');await p.keyboard.press('Escape');
 await p.click('#journal');await snap('journal');await p.keyboard.press('Escape');
 await p.evaluate(()=>{let g=focus(),b=objectives[0];setPlan(g,{advance:[P(b.x,b.y),P(b.x,b.y+50)]});hud();draw()})
 await snap('tasks');console.log(await p.locator('#pairPanel').innerText())
}
