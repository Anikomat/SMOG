'use strict'
const {chromium}=require('playwright')
const path=require('node:path'),assert=require('node:assert/strict'),{pathToFileURL}=require('node:url')
const root=path.resolve(__dirname,'../..'),proof=path.join(__dirname,'local/proof')
const screen=pathToFileURL(path.join(root,'outputs/地表细节/SMOG-地表对照.html')).href
async function check(){
 const browser=await chromium.launch({channel:'msedge',headless:true})
 try{
  for(const [width,height] of [[1440,900],[1280,720],[1024,768],[820,920],[390,844],[350,740]]){
   const page=await browser.newPage({viewport:{width,height},offline:true,hasTouch:width<800})
   const errors=[]
   page.on('pageerror',e=>errors.push(String(e)))
   page.on('request',req=>{if(!/^(file|data):/.test(req.url()))errors.push('Unexpected request '+req.url())})
   await page.goto(screen)
   const entries=page.locator('.choice')
   assert.equal(await entries.count(),13)
   assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),width)
   const decode=()=>page.evaluate(async()=>{
    const layers=[...document.querySelectorAll('.stage img')]
    await Promise.all(layers.map(im=>im.decode()))
    const rect=layers.map(im=>im.getBoundingClientRect().toJSON())
    return layers.every(im=>im.naturalWidth===1280&&im.naturalHeight===720)&&JSON.stringify(rect[0])===JSON.stringify(rect[1])
   })
   assert(await decode())
   const box=await page.locator('.stage').boundingBox()
   assert(Math.abs(box.width/box.height-16/9)<.002)
   console.log(width,'viewer',Math.round(box.width),Math.round(box.height),'height',await page.evaluate(()=>document.body.scrollHeight))
   await page.screenshot({path:path.join(proof,'viewer-'+width+'.png'),fullPage:true})
   await page.locator('#prev').click()
   assert.equal(await page.locator('#at').textContent(),'13')
   assert(await decode())
   assert(await page.evaluate(()=>document.querySelector('#current').src===document.querySelector('#past').src))
   await page.locator('#next').click()
   assert.equal(await page.locator('#at').textContent(),'01')
   await page.keyboard.press('d')
   assert.equal(await page.locator('#at').textContent(),'02')
   await page.keyboard.press('a')
   const scan=width===1440||width===390
   if(scan)for(let i=0;i<13;i++){
    await entries.nth(i).click()
    assert.equal(await page.locator('#at').textContent(),String(i+1).padStart(2,'0'))
    assert.equal(await entries.nth(i).getAttribute('aria-current'),'true')
    assert(await decode())
    assert(i===12||await page.evaluate(()=>document.querySelector('#current').src!==document.querySelector('#past').src))
   }
   await entries.nth(1).click()
   await page.locator('.zoom').click()
   assert(await decode())
   assert.equal(await page.locator('.zoom').getAttribute('aria-pressed'),'true')
   for(const v of [100,0,40]){
    await page.locator('[data-split="'+v+'"]').click()
    assert.equal(await page.locator('#wipe').inputValue(),String(v))
    assert.equal(await page.locator('[data-split="'+v+'"]').getAttribute('aria-pressed'),'true')
   }
   const selector=page.locator('#wipe')
   await selector.focus();await selector.press('Home')
   assert.equal(await selector.inputValue(),'0')
   await selector.press('End');assert.equal(await selector.inputValue(),'100')
   const target=await selector.boundingBox()
   const pt={x:target.x+target.width*.28,y:target.y+target.height*.42}
   if(width<800)await page.touchscreen.tap(pt.x,pt.y)
   else await page.mouse.click(pt.x,pt.y)
   assert(Math.abs(+await selector.inputValue()-28)<2)
   assert.deepEqual(errors,[])
   await page.close()
  }
 }finally{await browser.close()}
}
check().catch(e=>{console.error(e);process.exitCode=1})
